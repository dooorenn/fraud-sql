--	  1. Доля фрода по типам операций
--Цель: понять, в каких типах операций сидит фрод и насколько он частый
--Результат: TRANSFER 0.769%, CASH_OUT 0.184%

SELECT type,
	COUNT(*) AS cnt,
	SUM(isFraud) AS fraud_cnt,
	ROUND(100.0 * SUM(isFraud) / COUNT(*), 3) AS fraud_pct
FROM transactions
WHERE type IN ('TRANSFER', 'CASH_OUT')
GROUP BY type;

--	  2. Суммы фрода и не-фрода
--Цель: проверить, чем отличаются мошеннические операции по размеру суммы
--Результат: фрод 8213 операций, средняя сумма ~1 467 967, максимум 10 000 000;
--          не-фрод 2 762 196 операций, средняя ~314 115, максимум 92 445 517.
--          Фрод в среднем крупнее в ~4.7 раза. Потолок ровно в 10 млн у фрода
--          выглядит как особенность симулятора.

SELECT isFraud,
       COUNT(amount) AS count,
       CAST(ROUND(AVG(amount), 0) AS INTEGER) AS average,
       CAST(ROUND(MAX(amount), 0) AS INTEGER) AS max
FROM transactions
WHERE type IN ('TRANSFER', 'CASH_OUT')
GROUP BY isFraud;

--	  3. Базовая линия: действующее правило isFlaggedFraud
--Цель: оценить, сколько фрода ловит существующая в данных защита,
--     чтобы было с чем сравнивать свои правила
--Результат: помечено 16 операций, все фрод (precision 100%), но это
--          0.195% от всего фрода (recall). Действующее правило
--          пропускает 99.8% мошенничества.

SELECT SUM(isFlaggedFraud) AS flagged,
    SUM(CASE WHEN isFlaggedFraud = 1 AND isFraud = 1 THEN 1 ELSE 0 END) AS flagged_fraud,
    ROUND(100.0 * SUM(CASE WHEN isFlaggedFraud = 1 AND isFraud = 1 THEN 1 ELSE 0 END) / SUM(isFraud), 3) AS recall_pct
FROM transactions;

--  	4. Доля фрода по диапазонам сумм
--Цель: проверить, где по размеру суммы мошенничество встречается чаще,
--      и не вводит ли в заблуждение средняя сумма (из-за выбросов)
--Результат: доля фрода: до 10 тыс. 0.353%, 10-100 тыс. 0.189%,
--          100 тыс. - 1 млн 0.211%, от 1 млн 2.073%.
--          Зависимость не плавная: скачок только от 1 млн (в ~10 раз),
--          там 33% всего фрода при 4.7% операций. Больше всего фрода по
--          числу (3800) в диапазоне 100 тыс. - 1 млн из-за объёма операций.

SELECT CASE
        WHEN amount < 10000 THEN '1. до 10 тыс.'
        WHEN amount < 100000 THEN '2. 10-100 тыс.'
        WHEN amount < 1000000 THEN '3. 100 тыс. - 1 млн'
        ELSE '4. от 1 млн'
    END AS amount_range,
    COUNT(*) AS total,
    SUM(isFraud) AS fraud_cnt,
    ROUND(100.0 * SUM(isFraud) / COUNT(*), 3) AS fraud_pct
FROM transactions
WHERE type IN ('TRANSFER', 'CASH_OUT')
GROUP BY amount_range
ORDER BY amount_range;
