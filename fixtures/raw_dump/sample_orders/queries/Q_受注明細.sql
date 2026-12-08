SELECT TOP 100 T_受注.受注ID, T_顧客.顧客名, T_受注.受注日, T_商品.商品名, T_受注明細.数量, T_受注明細.金額, IIf([T_受注].[出荷済], "済", "未") AS 状態
FROM ((T_受注 INNER JOIN T_顧客 ON T_受注.顧客ID = T_顧客.顧客ID)
INNER JOIN T_受注明細 ON T_受注.受注ID = T_受注明細.受注ID)
INNER JOIN T_商品 ON T_受注明細.商品ID = T_商品.商品ID
WHERE T_受注.受注日 >= [Forms]![F_検索]![txt開始日] AND T_受注.受注日 <= #2026/12/08#
ORDER BY T_受注.受注ID, T_受注明細.明細ID;
