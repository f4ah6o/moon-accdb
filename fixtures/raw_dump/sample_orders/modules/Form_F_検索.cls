Option Compare Database
Option Explicit

Private Sub cmd印刷_Click()
    DoCmd.OpenReport "R_受注明細書", acViewPreview
End Sub
