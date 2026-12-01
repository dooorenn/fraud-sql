--  	1. Правило №1: перевод или вывод всего баланса отправителя
--Цель: проверить, насколько хорошо ловит фрод условие "сумма = старому
--      балансу и новый баланс = 0" среди TRANSFER и CASH_OUT
--Результат: подпадает 8024 операции, все фрод, честных 0.
--           Precision 100%, recall 97.7% (8024 из 8213, пропущено 189).
--           Идеальная точность скорее всего особенность синтетических данных.

SELECT isFraud,
       COUNT(*) AS count
FROM transactions
WHERE type IN ('TRANSFER', 'CASH_OUT')
	AND oldbalanceOrg = amount
	AND newbalanceOrig = 0
GROUP BY isFraud;

--  	2. Фрод, пропущенный правилом №1
--Цель: найти мошеннические операции, не попавшие под условие
--      "сумма = старому балансу и новый баланс = 0", и понять, чем они отличаются
--Результат: пропущено 189 случаев: TRANSFER 164, CASH_OUT 25.
--           В первых 20 строках видны паттерны: пустой счёт отправителя
--           до операции, переводы ровно на 10 000 000 (частичные),
--           частичные снятия.

SELECT *
FROM transactions
WHERE type IN ('TRANSFER', 'CASH_OUT')
	AND NOT (oldbalanceOrg = amount AND newbalanceOrig = 0)
	AND isFraud = 1
LIMIT 20;

SELECT type,
       COUNT(*) AS cnt
FROM transactions
WHERE type IN ('TRANSFER', 'CASH_OUT')
	AND NOT (oldbalanceOrg = amount AND newbalanceOrig = 0)
	AND isFraud = 1
GROUP BY type;

--  	3. Паттерны среди пропущенного правилом №1 фрода
--Цель: проверить, чем объясняются 189 мошеннических операций, не попавших
--      под правило "сумма = старому балансу и новый баланс = 0"
--Результат: из 189 (TRANSFER 164, CASH_OUT 25):
--           - amount = 10 000 000 (потолок): 145 (все TRANSFER), похоже на
--             дробление вывода;
--           - oldbalanceOrg = 0 (счёт уже пуст): 25, из них 21 CASH_OUT, 4 TRANSFER;
--           - любой из двух паттернов: 170 (21 + 149), не объяснены 19.

SELECT type,
    COUNT(*) AS cnt,
    SUM(CASE WHEN oldbalanceOrg = 0 THEN 1 ELSE 0 END) AS old_balance,
    SUM(CASE WHEN amount = 10000000 THEN 1 ELSE 0 END) AS huge_amount,
    SUM(CASE WHEN oldbalanceOrg = 0 OR amount = 10000000 THEN 1 ELSE 0 END) AS "1or2"
FROM transactions
WHERE type IN ('TRANSFER', 'CASH_OUT')
    AND NOT(oldbalanceOrg = amount AND newbalanceOrig = 0)
    AND isFraud = 1
GROUP BY type;


--  	4. Проверка паттернов пропущенного фрода на честных операциях
--Цель: понять, годятся ли "сумма = 10 000 000" и "счёт отправителя пуст"
--      как самостоятельные правила (считаем precision)
--Результат: amount = 10 000 000: фрод 287, честных 2920, precision ~9%
--           (фон ~0.3%, повышение в ~30 раз, но 91% срабатываний ложные).
--           oldbalanceOrg = 0: фрод 41, честных 1 308 541, precision ~0.003%,
--           ниже фона, признак бесполезен.

SELECT isFraud,
    COUNT(*) AS cnt
FROM transactions
WHERE type IN ('TRANSFER', 'CASH_OUT')
    AND amount = 10000000
GROUP BY isFraud;

SELECT isFraud,
    COUNT(*) AS cnt
FROM transactions
WHERE type IN ('TRANSFER', 'CASH_OUT')
    AND oldbalanceOrg = 0
GROUP BY isFraud;


--  	5. Баланс получателя как признак внутри паттернов пропущенного фрода
--Цель: проверить, отличается ли баланс получателя до операции (oldbalanceDest = 0)
--     у фрода и у честных операций внутри паттернов
--Результат: при пустом счёте отправителя (oldbalanceOrg = 0): нулевой баланс
--           получателя у 16 из 41 фродовых (39%) и у 1314 из 1 308 541 честных
--           (0.1%), precision сочетания ~1.2%.
--           При сумме 10 000 000: у 199 из 287 фродовых (69%) и у 588 из 2920
--           честных (20%), precision сочетания ~25% (у одного паттерна ~9%).

SELECT isFraud,
    COUNT(*) AS cnt,
    SUM(CASE WHEN oldbalanceDest = 0 THEN 1 ELSE 0 END) AS old_balance_dest
FROM transactions
WHERE type IN ('TRANSFER', 'CASH_OUT')
    AND oldbalanceOrg = 0
GROUP BY isFraud;

SELECT isFraud,
    COUNT(*) AS cnt,
    SUM(CASE WHEN oldbalanceDest = 0 THEN 1 ELSE 0 END) AS old_balance_dest
FROM transactions
WHERE type IN ('TRANSFER', 'CASH_OUT')
    AND amount = 10000000
GROUP BY isFraud;


--	6. Комбинация правил №1 и №2
--Цель: оценить, сколько фрода и ложных срабатываний даёт объединение
--      правила №1 (опустошение счёта) и правила №2 (сумма 10 000 000
--      и нулевой баланс получателя)
--Результат: фрод 8169, честных 588. Recall 99.46% (8169 из 8213),
--           precision 93.3%. Против правила №1 отдельно (recall 97.7%,
--           precision 100%): +145 пойманных случаев ценой 588 ложных.

SELECT isFraud,
    COUNT(*) AS cnt
FROM transactions
WHERE type IN ('TRANSFER', 'CASH_OUT')
    AND (
        (oldbalanceOrg = amount AND newbalanceOrig = 0)
        OR (amount = 10000000 AND oldbalanceDest = 0)
    )
GROUP BY isFraud;


--	7. Вклад правила №2 сверх правила №1
--Цель: оценить, сколько фрода правило №2 добавляет к правилу №1 и какой ценой
--Результат: новый вклад: фрод 145 операций (1.45 млрд), честных 588 (5.88 млрд).
--           Все операции ровно по 10 000 000, поэтому SUM(amount) равен cnt * 10 млн.
--           Precision нового вклада ~20%, подходит скорее для ручной проверки,
--           чем для автоблокировки.

SELECT isFraud,
    COUNT(*) AS cnt,
    SUM(amount) AS total_amount
FROM transactions
WHERE type IN ('TRANSFER', 'CASH_OUT')
    AND amount = 10000000
    AND oldbalanceDest = 0
    AND NOT (oldbalanceOrg = amount AND newbalanceOrig = 0)
GROUP BY isFraud;

--	8. Пары "перевод -> вывод на ту же сумму в тот же час"
--Цель: проверить, насколько массово мошенники выводят полученные деньги
--      сразу после перевода, и встречается ли такая связка у честных операций.
--Подготовка: индекс, чтобы самосоединение по 6 млн строк работало быстро.
--Результат: у 4078 из 4097 фродовых TRANSFER (99.5%) есть парный CASH_OUT
--           (тот же step и amount); у честных TRANSFER 864 из 528 812 (0.16%).
--           Precision правила ~82.5%, повышение вероятности фрода ~100x
--           относительно фона (0.77% среди TRANSFER).

CREATE INDEX idx_tsa ON transactions(type, step, amount);

SELECT t.isFraud,
    COUNT(DISTINCT t.rowid) AS transfers_with_pair
FROM transactions t
JOIN transactions c
    ON t.step = c.step
    AND t.amount = c.amount
WHERE t.type = 'TRANSFER'
    AND c.type = 'CASH_OUT'
GROUP BY t.isFraud;
