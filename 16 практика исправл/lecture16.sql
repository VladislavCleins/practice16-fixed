-- Проверки до опытов (lecture_16_checks.sql, сжатая версия в одну строку)
SELECT (SELECT count(*) FROM l16_fact_sales) AS facts,
       (SELECT count(*) FROM l16_src_order_items) AS src_items,
       (SELECT count(*) FROM l16_dim_customer) AS customer_versions,
       (SELECT count(*) FROM l16_v_customer_period_issues) AS period_issues,
       (SELECT count(*) FROM (SELECT order_id,line_no FROM l16_src_order_items EXCEPT SELECT order_id,line_no FROM l16_fact_sales) x) AS missing_in_fact,
       (SELECT count(*) FROM (SELECT order_id,line_no FROM l16_fact_sales EXCEPT SELECT order_id,line_no FROM l16_src_order_items) x) AS extra_in_fact,
       (SELECT count(*) FROM l16_fact_sales f JOIN l16_src_orders o ON o.order_id=f.order_id
         JOIN l16_dim_customer c ON c.customer_sk=f.customer_sk
         WHERE c.customer_id<>o.customer_id OR o.order_date<c.valid_from
            OR (c.valid_to IS NOT NULL AND o.order_date>=c.valid_to)) AS wrong_temporal_keys,
       (SELECT count(*) FROM l16_src_orders o LEFT JOIN l16_dim_date d ON d.calendar_date=o.order_date WHERE d.date_sk IS NULL) AS orders_outside_calendar,
       s.lines AS source_paid_lines, f.lines AS fact_paid_lines,
       s.revenue AS source_paid_revenue, f.revenue AS fact_paid_revenue,
       (s.lines=f.lines AND s.revenue=f.revenue) AS is_equal
FROM (SELECT count(*) AS lines, COALESCE(sum(round(i.quantity*i.unit_price*(1-i.discount_pct),2)),0)::numeric(18,2) AS revenue
      FROM l16_src_order_items i JOIN l16_src_orders o USING(order_id) WHERE o.order_status='paid') s
CROSS JOIN (SELECT count(*) AS lines, COALESCE(sum(net_amount),0)::numeric(18,2) AS revenue
            FROM l16_fact_sales WHERE order_status='paid') f;
SELECT 'src_customers' AS obj, count(*) AS n FROM l16_src_customers
UNION ALL SELECT 'dim_customer_versions', count(*) FROM l16_dim_customer
UNION ALL SELECT 'dim_product', count(*) FROM l16_dim_product
UNION ALL SELECT 'dim_date', count(*) FROM l16_dim_date
UNION ALL SELECT 'src_orders', count(*) FROM l16_src_orders
UNION ALL SELECT 'src_order_items', count(*) FROM l16_src_order_items
UNION ALL SELECT 'fact_sales', count(*) FROM l16_fact_sales ORDER BY obj;
SELECT count(*) AS customers_with_two_versions FROM (SELECT customer_id FROM l16_dim_customer GROUP BY customer_id HAVING count(*)=2) s;
SELECT * FROM l16_v_sales_by_historical_region ORDER BY region;

-- Задание 1 (A). Зерно факта
SELECT count(*) AS fact_lines, count(DISTINCT order_id) AS distinct_orders, sum(quantity) AS pieces FROM l16_fact_sales;

-- Задание 2 (B). История клиентов 1610005 и 1610001
SELECT customer_sk, customer_id, region, segment, valid_from, valid_to, is_current
FROM l16_dim_customer WHERE customer_id IN (1610005, 1610001) ORDER BY customer_id, valid_from;
SELECT dd.calendar_date, c.region, sum(f.net_amount) AS net
FROM l16_fact_sales f JOIN l16_dim_date dd ON dd.date_sk = f.date_sk JOIN l16_dim_customer c ON c.customer_sk = f.customer_sk
WHERE c.customer_id = 1610005 GROUP BY 1, 2 ORDER BY 1;

-- Задание 3 (C). SCD Type 1 и повтор
SELECT l16_correct_customer_name(1610005, 'Клиент 005 — имя уточнено');
SELECT customer_sk, customer_name, valid_from, valid_to FROM l16_dim_customer WHERE customer_id = 1610005 ORDER BY valid_from;
SELECT l16_correct_customer_name(1610005, 'Клиент 005 — имя уточнено');
SELECT customer_sk, customer_name, valid_from, valid_to FROM l16_dim_customer WHERE customer_id = 1610005 ORDER BY valid_from;
SELECT count(*) AS versions FROM l16_dim_customer;

-- Задание 4 (D). SCD Type 2
SELECT f.customer_sk, count(*) AS fact_lines_before FROM l16_fact_sales f JOIN l16_dim_customer c USING (customer_sk) WHERE c.customer_id = 1610001 GROUP BY 1;
SELECT l16_change_customer_scd2(1610001, 'Центр', 'VIP', DATE '2025-03-15') AS new_customer_sk;
SELECT customer_sk, region, segment, valid_from, valid_to, is_current FROM l16_dim_customer WHERE customer_id = 1610001 ORDER BY valid_from;
SELECT f.customer_sk, c.region, count(*) AS fact_lines_after, min(dd.calendar_date) AS first_date, max(dd.calendar_date) AS last_date
FROM l16_fact_sales f JOIN l16_dim_customer c USING (customer_sk) JOIN l16_dim_date dd ON dd.date_sk = f.date_sk
WHERE c.customer_id = 1610001 GROUP BY 1, 2 ORDER BY 1;
SELECT count(*) AS all_fact_lines FROM l16_fact_sales;
SELECT count(*) AS versions FROM l16_dim_customer;
SELECT * FROM l16_v_customer_period_issues;
SELECT l16_change_customer_scd2(1610001, 'Центр', 'VIP', DATE '2025-03-15') AS repeat_same_call;
SELECT count(*) AS versions_after_repeat FROM l16_dim_customer;

-- Задание 5 (E). Поздние заказы
INSERT INTO l16_src_orders(order_id,customer_id,order_date,order_status)
VALUES (1669001,1610001,DATE '2025-02-10','paid'), (1669002,1610001,DATE '2025-04-20','paid')
ON CONFLICT(order_id) DO NOTHING;
INSERT INTO l16_src_order_items(order_id,line_no,product_id,quantity,unit_price,discount_pct)
VALUES (1669001,1,1620001,2,127.00,0), (1669002,1,1620002,1,154.00,0.10)
ON CONFLICT(order_id,line_no) DO NOTHING;
SELECT l16_refresh_facts() AS new_or_updated_facts;
SELECT f.order_id, dd.calendar_date, c.customer_sk, c.region, c.segment, f.net_amount
FROM l16_fact_sales f JOIN l16_dim_date dd ON dd.date_sk = f.date_sk JOIN l16_dim_customer c ON c.customer_sk = f.customer_sk
WHERE f.order_id IN (1669001, 1669002) ORDER BY f.order_id;
INSERT INTO l16_src_orders(order_id,customer_id,order_date,order_status)
VALUES (1669001,1610001,DATE '2025-02-10','paid'), (1669002,1610001,DATE '2025-04-20','paid')
ON CONFLICT(order_id) DO NOTHING;
INSERT INTO l16_src_order_items(order_id,line_no,product_id,quantity,unit_price,discount_pct)
VALUES (1669001,1,1620001,2,127.00,0), (1669002,1,1620002,1,154.00,0.10)
ON CONFLICT(order_id,line_no) DO NOTHING;
SELECT l16_refresh_facts() AS after_repeat_insert;
SELECT count(*) AS all_fact_lines FROM l16_fact_sales;

-- Задание 6 (F). Исторический и текущий регион
SELECT c.region AS historical_region, sum(f.net_amount) FILTER(WHERE f.order_status='paid') AS revenue
FROM l16_fact_sales f JOIN l16_dim_customer c ON c.customer_sk = f.customer_sk GROUP BY c.region ORDER BY c.region;
SELECT sc.current_region AS current_region, sum(f.net_amount) FILTER(WHERE f.order_status='paid') AS revenue
FROM l16_fact_sales f JOIN l16_dim_customer c ON c.customer_sk = f.customer_sk
JOIN l16_src_customers sc ON sc.customer_id = c.customer_id GROUP BY sc.current_region ORDER BY sc.current_region;
SELECT count(DISTINCT region) AS regions FROM l16_dim_customer;
SELECT (SELECT sum(net_amount) FROM l16_fact_sales WHERE order_status='paid') AS total_paid;
-- конкретный заказ 1660005 (клиент 1610005, январь)
SELECT f.order_id, dd.calendar_date, c.region AS historical_region, sc.current_region, sum(f.net_amount) AS net
FROM l16_fact_sales f JOIN l16_dim_customer c ON c.customer_sk = f.customer_sk
JOIN l16_dim_date dd ON dd.date_sk = f.date_sk
JOIN l16_src_customers sc ON sc.customer_id = c.customer_id
WHERE f.order_id = 1660005 AND f.order_status = 'paid' GROUP BY 1, 2, 3, 4;

-- Задание 7 (G). Идемпотентность
SELECT l16_refresh_facts() AS expected_zero;

-- Задание 8 (H). Изменение статуса
SELECT order_id, order_status FROM l16_src_orders WHERE order_id = 1660008;
SELECT sum(net_amount) AS paid_before FROM l16_fact_sales WHERE order_status = 'paid';
UPDATE l16_src_orders SET order_status = 'paid' WHERE order_id = 1660008 AND order_status IS DISTINCT FROM 'paid';
SELECT l16_refresh_facts() AS updated_fact_rows;
SELECT order_id, line_no, order_status, net_amount FROM l16_fact_sales WHERE order_id = 1660008 ORDER BY line_no;
SELECT sum(net_amount) AS paid_after FROM l16_fact_sales WHERE order_status = 'paid';
UPDATE l16_src_orders SET order_status = 'paid' WHERE order_id = 1660008 AND order_status IS DISTINCT FROM 'paid';
SELECT l16_refresh_facts() AS repeat_zero;
SELECT sum(net_amount) AS paid_after_repeat FROM l16_fact_sales WHERE order_status = 'paid';

-- Проверки после опытов
SELECT (SELECT count(*) FROM l16_fact_sales) AS facts,
       (SELECT count(*) FROM l16_src_order_items) AS src_items,
       (SELECT count(*) FROM l16_dim_customer) AS customer_versions,
       (SELECT count(*) FROM l16_v_customer_period_issues) AS period_issues,
       (SELECT count(*) FROM (SELECT order_id,line_no FROM l16_src_order_items EXCEPT SELECT order_id,line_no FROM l16_fact_sales) x) AS missing_in_fact,
       (SELECT count(*) FROM (SELECT order_id,line_no FROM l16_fact_sales EXCEPT SELECT order_id,line_no FROM l16_src_order_items) x) AS extra_in_fact,
       (SELECT count(*) FROM l16_fact_sales f JOIN l16_src_orders o ON o.order_id=f.order_id
         JOIN l16_dim_customer c ON c.customer_sk=f.customer_sk
         WHERE c.customer_id<>o.customer_id OR o.order_date<c.valid_from
            OR (c.valid_to IS NOT NULL AND o.order_date>=c.valid_to)) AS wrong_temporal_keys,
       (SELECT count(*) FROM l16_src_orders o LEFT JOIN l16_dim_date d ON d.calendar_date=o.order_date WHERE d.date_sk IS NULL) AS orders_outside_calendar,
       s.lines AS source_paid_lines, f.lines AS fact_paid_lines,
       s.revenue AS source_paid_revenue, f.revenue AS fact_paid_revenue,
       (s.lines=f.lines AND s.revenue=f.revenue) AS is_equal
FROM (SELECT count(*) AS lines, COALESCE(sum(round(i.quantity*i.unit_price*(1-i.discount_pct),2)),0)::numeric(18,2) AS revenue
      FROM l16_src_order_items i JOIN l16_src_orders o USING(order_id) WHERE o.order_status='paid') s
CROSS JOIN (SELECT count(*) AS lines, COALESCE(sum(net_amount),0)::numeric(18,2) AS revenue
            FROM l16_fact_sales WHERE order_status='paid') f;
SELECT * FROM l16_v_sales_by_historical_region ORDER BY region;
SELECT (SELECT COALESCE(sum(paid_revenue),0) FROM l16_v_sales_by_historical_region) AS region_revenue, (SELECT COALESCE(sum(net_amount),0) FROM l16_fact_sales WHERE order_status='paid') AS fact_revenue;
