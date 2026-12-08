Attribute VB_Name = "M_共通"
Option Compare Database
Option Explicit

Declare PtrSafe Function GetTickCount Lib "kernel32" () As Long

Public Function 税込(ByVal 金額 As Currency) As Currency
    税込 = 金額 * 1.1
End Function

Public Sub Excel出力()
    Dim xl As Object
    Set xl = CreateObject("Excel.Application")
    xl.Workbooks.Open "C:\work\out.xlsx"
End Sub
