<#
.SYNOPSIS
    Stage 1 Extractor for moon-accdb: exports an MS Access (.accdb/.mdb) file to the
    UTF-8 `raw_dump/` directory contract (`schemas/raw/*.schema.json`) via COM SaveAsText + DAO.

.NOTES
    UNVERIFIED ON WINDOWS: authored on Linux where MS Access is unavailable.
    Run against a real .accdb on Windows with MS Access installed, then verify the output
    against `node scripts/validate_schemas.mjs` before treating Access semantics as measured.

.PARAMETER AccdbPath
    Path to the source .accdb / .mdb file.

.PARAMETER OutDir
    Destination directory for `raw_dump/` output.

.PARAMETER IncludeLinked
    Also dump rows from linked tables (`Connect` non-empty). Off by default.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [string]$AccdbPath,

    [Parameter(Mandatory = $true)]
    [string]$OutDir,

    [switch]$IncludeLinked
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

# Access AcObjectType constants (Microsoft Learn)
$acQuery  = 1
$acForm   = 2
$acReport = 3
$acMacro  = 4
$acModule = 5

$utf8NoBom = New-Object System.Text.UTF8Encoding($false)

function Write-Utf8Lf {
    param([string]$Path, [string]$Content)
    $dir = Split-Path -Parent $Path
    if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
    $normalized = $Content -replace "`r`n", "`n" -replace "`r", "`n"
    [System.IO.File]::WriteAllText($Path, $normalized, $utf8NoBom)
}

function Convert-SaveAsTextToUtf8 {
    param([string]$TempPath, [string]$DestPath)
    # Access SaveAsText writes UTF-16LE (BOM) for Unicode DBs or local ANSI (e.g. Shift_JIS)
    $bytes = [System.IO.File]::ReadAllBytes($TempPath)
    if ($bytes.Length -ge 2 -and $bytes[0] -eq 0xFF -and $bytes[1] -eq 0xFE) {
        $text = [System.Text.Encoding]::Unicode.GetString($bytes, 2, $bytes.Length - 2)
    } elseif ($bytes.Length -ge 3 -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF) {
        $text = [System.Text.Encoding]::UTF8.GetString($bytes, 3, $bytes.Length - 3)
    } else {
        $text = [System.Text.Encoding]::Default.GetString($bytes)
    }
    Write-Utf8Lf -Path $DestPath -Content $text
}

function Format-CellValue {
    param($Value, [int]$DaoType)
    if ($null -eq $Value -or $Value -is [System.DBNull]) { return $null }
    switch ($DaoType) {
        1 { return [bool]$Value }                                                  # dbBoolean
        5 { return ([decimal]$Value).ToString("0.0000", [Globalization.CultureInfo]::InvariantCulture) } # dbCurrency
        8 { return ([datetime]$Value).ToString("yyyy-MM-ddTHH:mm:ss", [Globalization.CultureInfo]::InvariantCulture) } # dbDate
        default { return $Value }
    }
}

$absAccdb = (Resolve-Path $AccdbPath).Path
$absOut = [System.IO.Path]::GetFullPath($OutDir)
foreach ($sub in @("data", "queries", "reports", "forms", "modules")) {
    New-Item -ItemType Directory -Path (Join-Path $absOut $sub) -Force | Out-Null
}

$tmpFile = Join-Path ([System.IO.Path]::GetTempPath()) ("moon_accdb_" + [Guid]::NewGuid().ToString("N") + ".txt")
$access = $null
try {
    $access = New-Object -ComObject Access.Application
    $access.Visible = $false
    $access.OpenCurrentDatabase($absAccdb, $false)
    $db = $access.CurrentDb()

    # 1. Schema + Table Data
    $tables = @()
    foreach ($tdf in $db.TableDefs) {
        $tname = [string]$tdf.Name
        if ($tname.StartsWith("MSys") -or $tname.StartsWith("~TMP")) { continue }

        $connect = if ([string]::IsNullOrEmpty($tdf.Connect)) { $null } else { [string]$tdf.Connect }
        $srcTable = if ([string]::IsNullOrEmpty($tdf.SourceTableName)) { $null } else { [string]$tdf.SourceTableName }

        $cols = @()
        foreach ($fld in $tdf.Fields) {
            $dflt = if ([string]::IsNullOrEmpty([string]$fld.DefaultValue)) { $null } else { [string]$fld.DefaultValue }
            $rule = if ([string]::IsNullOrEmpty([string]$fld.ValidationRule)) { $null } else { [string]$fld.ValidationRule }
            $sizeVal = if ($fld.Type -eq 10) { [int]$fld.Size } else { $null }
            $cols += [ordered]@{
                name              = [string]$fld.Name
                dao_type          = [int]$fld.Type
                size              = $sizeVal
                attributes        = [int]$fld.Attributes
                required          = [bool]$fld.Required
                allow_zero_length = [bool]$fld.AllowZeroLength
                default_value     = $dflt
                validation_rule   = $rule
                ordinal           = [int]$fld.OrdinalPosition
            }
        }

        $indexes = @()
        foreach ($idx in $tdf.Indexes) {
            if ([bool]$idx.Foreign) { continue }
            $ifields = @()
            foreach ($ifld in $idx.Fields) {
                $desc = (([int]$ifld.Attributes) -band 1) -ne 0
                $ifields += ,@([string]$ifld.Name, $desc)
            }
            $indexes += [ordered]@{
                name    = [string]$idx.Name
                fields  = $ifields
                primary = [bool]$idx.Primary
                unique  = [bool]$idx.Unique
            }
        }

        $tables += [ordered]@{
            name         = $tname
            connect      = $connect
            source_table = $srcTable
            columns      = $cols
            indexes      = $indexes
        }

        if ($null -eq $connect -or $IncludeLinked) {
            $rs = $db.OpenRecordset($tname, 4) # dbOpenSnapshot
            $sb = New-Object System.Text.StringBuilder
            try {
                while (-not $rs.EOF) {
                    $row = [ordered]@{}
                    foreach ($fld in $rs.Fields) {
                        $row[[string]$fld.Name] = Format-CellValue -Value $fld.Value -DaoType ([int]$fld.Type)
                    }
                    [void]$sb.AppendLine(($row | ConvertTo-Json -Compress -Depth 4))
                    $rs.MoveNext()
                }
            } finally {
                $rs.Close()
            }
            Write-Utf8Lf -Path (Join-Path $absOut "data\$tname.jsonl") -Content $sb.ToString()
        }
    }

    $relations = @()
    foreach ($rel in $db.Relations) {
        if ([string]$rel.Name -like "MSys*") { continue }
        $rfields = @()
        foreach ($rf in $rel.Fields) {
            $rfields += ,@([string]$rf.Name, [string]$rf.ForeignName)
        }
        $relations += [ordered]@{
            name          = [string]$rel.Name
            table         = [string]$rel.Table
            foreign_table = [string]$rel.ForeignTable
            fields        = $rfields
            attributes    = [int]$rel.Attributes
        }
    }

    $schemaObj = [ordered]@{
        raw_version = 1
        tables      = $tables
        relations   = $relations
    }
    Write-Utf8Lf -Path (Join-Path $absOut "schema.json") -Content (($schemaObj | ConvertTo-Json -Depth 10) + "`n")

    # 2. Queries
    foreach ($qdf in $db.QueryDefs) {
        $qname = [string]$qdf.Name
        if ($qname.StartsWith("~")) { continue }
        Write-Utf8Lf -Path (Join-Path $absOut "queries\$qname.sql") -Content ([string]$qdf.SQL)
        $access.SaveAsText($acQuery, $qname, $tmpFile)
        Convert-SaveAsTextToUtf8 -TempPath $tmpFile -DestPath (Join-Path $absOut "queries\$qname.txt")
    }

    # 3. Reports, Forms, Modules
    foreach ($obj in $access.CurrentProject.AllReports) {
        $rname = [string]$obj.Name
        $access.SaveAsText($acReport, $rname, $tmpFile)
        Convert-SaveAsTextToUtf8 -TempPath $tmpFile -DestPath (Join-Path $absOut "reports\$rname.txt")
    }
    foreach ($obj in $access.CurrentProject.AllForms) {
        $fname = [string]$obj.Name
        $access.SaveAsText($acForm, $fname, $tmpFile)
        Convert-SaveAsTextToUtf8 -TempPath $tmpFile -DestPath (Join-Path $absOut "forms\$fname.txt")
    }
    foreach ($obj in $access.CurrentProject.AllModules) {
        $mname = [string]$obj.Name
        $access.SaveAsText($acModule, $mname, $tmpFile)
        Convert-SaveAsTextToUtf8 -TempPath $tmpFile -DestPath (Join-Path $absOut "modules\$mname.bas")
    }

    Write-Host "Export complete: $absOut"
} finally {
    if (Test-Path $tmpFile) { Remove-Item $tmpFile -Force -ErrorAction SilentlyContinue }
    if ($null -ne $access) {
        try { $access.CloseCurrentDatabase() } catch {}
        try { $access.Quit() } catch {}
        [void][System.Runtime.InteropServices.Marshal]::ReleaseComObject($access)
    }
}
