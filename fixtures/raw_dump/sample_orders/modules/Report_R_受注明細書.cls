Option Compare Database
Option Explicit

Private Sub 詳細_Format(Cancel As Integer, FormatCount As Integer)
    Me.商品名.ForeColor = IIf(Me.受注ID Mod 2 = 0, 0, 255)
End Sub
