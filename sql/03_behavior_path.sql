-- ============================================================
-- 03 时段、分布与路径（Q3 ~ Q6）
-- ============================================================
USE user_behavior_analysis;
-- 关键：ts 是 UTC 秒，必须把会话时区钉死为 UTC，
-- 否则 FROM_UNIXTIME 会按本机 +08:00 平移 8 小时（表现为"高峰在 5 点"）
SET time_zone = '+00:00';

-- ---------- Q3 用户活跃时段分布（按小时） ----------
SELECT HOUR(FROM_UNIXTIME(ts))            AS 小时,
       COUNT(*)                           AS 行为次数,
       COUNT(DISTINCT user_id)            AS 活跃用户数,
       ROUND(100 * COUNT(*) / SUM(COUNT(*)) OVER (), 2) AS 行为占比,
       ROUND(COUNT(*) / COUNT(DISTINCT user_id), 2)     AS 人均行为次数
FROM raw_behavior
GROUP BY 小时
ORDER BY 行为次数 DESC;

-- ---------- Q4 人均行为次数的分布与分位数 ----------
WITH per_user AS (
    SELECT user_id, COUNT(*) AS n FROM raw_behavior GROUP BY user_id
),
ranked AS (
    SELECT n,
           ROW_NUMBER() OVER (ORDER BY n) AS rn,
           COUNT(*) OVER ()               AS total
    FROM per_user
)
SELECT (SELECT ROUND(AVG(n), 2) FROM per_user) AS 均值,
       (SELECT MAX(n) FROM per_user)           AS 最大值,
       MAX(CASE WHEN rn = FLOOR(total * 0.25) THEN n END) AS P25,
       MAX(CASE WHEN rn = FLOOR(total * 0.50) THEN n END) AS P50,
       MAX(CASE WHEN rn = FLOOR(total * 0.75) THEN n END) AS P75,
       MAX(CASE WHEN rn = FLOOR(total * 0.90) THEN n END) AS P90,
       MAX(CASE WHEN rn = FLOOR(total * 0.99) THEN n END) AS P99
FROM ranked;

-- 辅助：分档人数（看长尾有多长）
WITH per_user AS (SELECT user_id, COUNT(*) AS n FROM raw_behavior GROUP BY user_id)
SELECT CASE WHEN n <= 5 THEN '1-5' WHEN n <= 10 THEN '6-10'
            WHEN n <= 20 THEN '11-20' WHEN n <= 50 THEN '21-50'
            ELSE '50+' END AS 行为次数区间,
       COUNT(*) AS 用户数,
       ROUND(100 * COUNT(*) / SUM(COUNT(*)) OVER (), 2) AS 占比
FROM per_user
GROUP BY 行为次数区间
ORDER BY MIN(n);

-- ---------- Q5 品类行为路径特征 ----------
WITH c AS (
    SELECT category_id,
           SUM(behavior_type = 'pv')   AS pv,
           SUM(behavior_type = 'cart') AS cart,
           SUM(behavior_type = 'fav')  AS fav,
           SUM(behavior_type = 'buy')  AS buy
    FROM raw_behavior GROUP BY category_id
)
SELECT category_id AS 品类,
       pv           AS 浏览量,
       ROUND(100 * pv / SUM(pv) OVER (), 2) AS 浏览占比,
       ROUND(100 * cart / pv, 2) AS 加购率,
       ROUND(100 * fav  / pv, 2) AS 收藏率,
       ROUND(100 * buy  / pv, 2) AS 购买转化率
FROM c
ORDER BY 购买转化率 DESC;

-- ---------- Q6 复购用户 vs 一次性用户的行为路径差异 ----------
-- 复购口径：购买发生在 ≥2 个不同自然日（跨天复购才算，同一天下多单不算）
WITH buyers AS (
    SELECT user_id,
           COUNT(DISTINCT DATE(FROM_UNIXTIME(ts))) AS buy_days
    FROM raw_behavior WHERE behavior_type = 'buy'
    GROUP BY user_id
),
agg AS (
    SELECT user_id,
           COUNT(*)                          AS events,
           SUM(behavior_type = 'pv')         AS pv_cnt,
           COUNT(DISTINCT DATE(FROM_UNIXTIME(ts))) AS active_days,
           MAX(behavior_type = 'cart')       AS has_cart,
           MAX(behavior_type = 'fav')        AS has_fav,
           MIN(CASE WHEN behavior_type = 'pv' THEN ts END)  AS first_pv,
           MIN(CASE WHEN behavior_type = 'buy' THEN ts END) AS first_buy
    FROM raw_behavior GROUP BY user_id
)
SELECT CASE WHEN b.buy_days >= 2 THEN '复购用户' ELSE '一次性用户' END AS 用户类型,
       COUNT(*)                                             AS 人数,
       ROUND(AVG(a.events), 2)                              AS 人均行为次数,
       ROUND(AVG(a.pv_cnt), 2)                              AS 人均浏览次数,
       ROUND(AVG(a.active_days), 2)                         AS 人均活跃天数,
       ROUND(100 * AVG(a.has_cart), 1)                      AS 加购用户占比,
       ROUND(100 * AVG(a.has_fav), 1)                       AS 收藏用户占比,
       ROUND(AVG(TIMESTAMPDIFF(HOUR, FROM_UNIXTIME(a.first_pv), FROM_UNIXTIME(a.first_buy))), 1) AS 首次购买决策时长小时
FROM buyers b
JOIN agg a ON a.user_id = b.user_id
GROUP BY 用户类型
ORDER BY 人数 DESC;
