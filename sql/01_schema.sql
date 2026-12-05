-- ============================================================
-- 01 建库建表：用户行为漏斗与留存分析（Taobao UserBehavior 同构数据）
-- MySQL 8.0
-- ============================================================
DROP DATABASE IF EXISTS user_behavior_analysis;
CREATE DATABASE user_behavior_analysis DEFAULT CHARACTER SET utf8mb4;
USE user_behavior_analysis;

CREATE TABLE raw_behavior (
    user_id       BIGINT       NOT NULL COMMENT '用户 ID',
    item_id       BIGINT       NOT NULL COMMENT '商品 ID',
    category_id   INT          NOT NULL COMMENT '品类 ID',
    behavior_type VARCHAR(10)  NOT NULL COMMENT 'pv 浏览 / cart 加购 / fav 收藏 / buy 购买',
    ts            BIGINT       NOT NULL COMMENT '行为时间戳（秒级 Unix 时间）',
    KEY idx_user (user_id),
    KEY idx_ts (ts),
    KEY idx_type (behavior_type)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='原始行为日志（一行一次行为）';

-- 校验：应返回 995254 / 56000 / 793 / 2017-11-25 / 2017-12-03
SELECT COUNT(*)                        AS 总行数,
       COUNT(DISTINCT user_id)         AS 用户数,
       COUNT(DISTINCT item_id)         AS 商品数,
       MIN(DATE(FROM_UNIXTIME(ts)))    AS 起始日,
       MAX(DATE(FROM_UNIXTIME(ts)))    AS 结束日
FROM raw_behavior;
