-- ============================================================
-- 02 漏斗与留存（Q1、Q2）
-- ============================================================
USE user_behavior_analysis;
-- 关键：ts 是 UTC 秒，必须把会话时区钉死为 UTC，
-- 否则 FROM_UNIXTIME 会按本机 +08:00 平移 8 小时（表现为"高峰在 5 点"）
SET time_zone = '+00:00';

-- ---------- Q1 用户级四步漏斗 ----------
-- 口径：用户在某行为上出现过至少一次即计入该层（不去重商品、不做路径约束）。
--       注意：真实淘宝数据中"收藏人数"常常高于"加购人数"，四步漏斗会不单调；
--       遇到这种情况应改为三步：浏览 → 深度互动（加购 ∪ 收藏）→ 购买。
WITH u AS (
    SELECT user_id,
           MAX(behavior_type = 'pv')   AS has_pv,
           MAX(behavior_type = 'cart') AS has_cart,
           MAX(behavior_type = 'fav')  AS has_fav,
           MAX(behavior_type = 'buy')  AS has_buy
    FROM raw_behavior
    GROUP BY user_id
)
SELECT 1 AS 步骤序号, '浏览' AS 步骤,
       SUM(has_pv) AS 人数, NULL AS 较上一步转化率, 100.00 AS 累计转化率 FROM u
UNION ALL
SELECT 2, '加购', SUM(has_cart),
       ROUND(100 * SUM(has_cart) / SUM(has_pv), 2),
       ROUND(100 * SUM(has_cart) / SUM(has_pv), 2) FROM u
UNION ALL
SELECT 3, '收藏', SUM(has_fav),
       ROUND(100 * SUM(has_fav) / SUM(has_cart), 2),
       ROUND(100 * SUM(has_fav) / SUM(has_pv), 2) FROM u
UNION ALL
SELECT 4, '购买', SUM(has_buy),
       ROUND(100 * SUM(has_buy) / SUM(has_fav), 2),
       ROUND(100 * SUM(has_buy) / SUM(has_pv), 2) FROM u
ORDER BY 步骤序号;

-- ---------- Q2 次日留存 / 七日留存 ----------
-- 口径：首日 = 用户在本数据集内第一次出现的日期；N 日留存 = 首日后第 N 天仍活跃的用户占比。
--       分母只统计"窗口足够"的首日人群（首日 + N 天仍在数据集日期范围内）。
WITH first_day AS (
    SELECT user_id, MIN(DATE(FROM_UNIXTIME(ts))) AS d0
    FROM raw_behavior GROUP BY user_id
),
active AS (
    SELECT DISTINCT user_id, DATE(FROM_UNIXTIME(ts)) AS d
    FROM raw_behavior
),
bounds AS (SELECT MIN(DATE(FROM_UNIXTIME(ts))) AS dmin, MAX(DATE(FROM_UNIXTIME(ts))) AS dmax FROM raw_behavior),
paired AS (
    SELECT f.user_id, f.d0, a.d, b.dmin, b.dmax
    FROM first_day f
    JOIN active a ON a.user_id = f.user_id
    CROSS JOIN bounds b
)
SELECT 1 AS 留存天数,
       COUNT(DISTINCT CASE WHEN d = DATE_ADD(d0, INTERVAL 1 DAY) THEN user_id END) AS 留存人数,
       COUNT(DISTINCT CASE WHEN DATE_ADD(d0, INTERVAL 1 DAY) <= dmax THEN user_id END) AS 可观测人数,
       ROUND(100 * COUNT(DISTINCT CASE WHEN d = DATE_ADD(d0, INTERVAL 1 DAY) THEN user_id END)
             / COUNT(DISTINCT CASE WHEN DATE_ADD(d0, INTERVAL 1 DAY) <= dmax THEN user_id END), 2) AS 留存率
FROM paired
UNION ALL
SELECT 7,
       COUNT(DISTINCT CASE WHEN d = DATE_ADD(d0, INTERVAL 7 DAY) THEN user_id END),
       COUNT(DISTINCT CASE WHEN DATE_ADD(d0, INTERVAL 7 DAY) <= dmax THEN user_id END),
       ROUND(100 * COUNT(DISTINCT CASE WHEN d = DATE_ADD(d0, INTERVAL 7 DAY) THEN user_id END)
             / COUNT(DISTINCT CASE WHEN DATE_ADD(d0, INTERVAL 7 DAY) <= dmax THEN user_id END), 2)
FROM paired;

-- ---------- Q2 补充：按首日拆开的留存曲线（看哪天进来的用户更黏） ----------
WITH first_day AS (
    SELECT user_id, MIN(DATE(FROM_UNIXTIME(ts))) AS d0 FROM raw_behavior GROUP BY user_id
),
active AS (SELECT DISTINCT user_id, DATE(FROM_UNIXTIME(ts)) AS d FROM raw_behavior),
bounds AS (SELECT MAX(DATE(FROM_UNIXTIME(ts))) AS dmax FROM raw_behavior)
SELECT f.d0 AS 首日,
       COUNT(DISTINCT f.user_id) AS 新增用户,
       ROUND(100 * COUNT(DISTINCT CASE WHEN a.d = DATE_ADD(f.d0, INTERVAL 1 DAY) THEN f.user_id END)
             / COUNT(DISTINCT CASE WHEN DATE_ADD(f.d0, INTERVAL 1 DAY) <= b.dmax THEN f.user_id END), 2) AS 次日留存率
FROM first_day f
JOIN active a ON a.user_id = f.user_id
CROSS JOIN bounds b
GROUP BY f.d0
ORDER BY f.d0;
