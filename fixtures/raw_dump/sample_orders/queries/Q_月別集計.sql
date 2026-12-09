TRANSFORM Sum(T_受注明細.金額) AS 合計
SELECT T_顧客.顧客名
FROM (T_受注 INNER JOIN T_顧客 ON T_受注.顧客ID = T_顧客.顧客ID)
INNER JOIN T_受注明細 ON T_受注.受注ID = T_受注明細.受注ID
GROUP BY T_顧客.顧客名
PIVOT Format(T_受注.受注日, "yyyy-mm");
