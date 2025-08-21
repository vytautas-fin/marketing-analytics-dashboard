
-- The purpose of this view is to have a raw_events table with a formatted dates, additional helper collumns & applied data cleaning around purchase events.
CREATE VIEW

`vt-turing-1.google_store_analytics.raw_events_view` AS 

(

WITH
-- raw_events table with formatted date/time and helper columns
modified_raw_events AS (
SELECT
    ROW_NUMBER() OVER(PARTITION BY user_pseudo_id, event_date, event_name ORDER BY event_timestamp ASC) AS event_num,
    ROW_NUMBER() OVER(PARTITION BY user_pseudo_id, event_date, transaction_id, total_item_quantity ORDER BY event_timestamp ASC) AS purchase_dedupe_flag,
    DATE(FORMAT_DATE('%Y-%m-%d', PARSE_DATE('%Y%m%d', event_date))) AS event_date, 
    event_name,
    user_pseudo_id,
    category as device,
    country,
    medium,
    campaign,
    total_item_quantity,
    event_value_in_usd,
    TIMESTAMP(FORMAT_TIMESTAMP('%Y-%m-%d %H:%M:%S UTC', TIMESTAMP_MICROS(event_timestamp))) AS event_timestamp,
    LAG(TIMESTAMP(FORMAT_TIMESTAMP('%Y-%m-%d %H:%M:%S UTC', TIMESTAMP_MICROS(event_timestamp))), 1) OVER (PARTITION BY user_pseudo_id ORDER BY event_timestamp) AS previous_event_timestamp,
    TIMESTAMP(FORMAT_TIMESTAMP('%Y-%m-%d %H:%M:%S UTC', TIMESTAMP_MICROS(user_first_touch_timestamp))) AS user_first_touch_timestamp
FROM `tc-da-1.turing_data_analytics.raw_events` raw_events
),

-- seperate purchase events
purchase_events_clean AS (
  SELECT
     mre.* EXCEPT(event_num, purchase_dedupe_flag),
    ROW_NUMBER() OVER(PARTITION BY user_pseudo_id, event_date ORDER BY event_timestamp ASC) AS daily_purchase_num,
    ROW_NUMBER() OVER(PARTITION BY user_pseudo_id ORDER BY event_timestamp ASC) AS purchase_num,
    DENSE_RANK() OVER(PARTITION BY user_pseudo_id ORDER BY event_date ASC) AS purchase_num_dense_by_day
  FROM (
        SELECT * 
        FROM modified_raw_events
        WHERE 1=1
            AND event_name = 'purchase'
            AND purchase_dedupe_flag = 1
            AND total_item_quantity >= 1
            AND event_value_in_usd >= 0.01
        ) AS mre 
),

-- non-purchase events
non_purchase_events AS (
  SELECT
    event_date, 
    event_name,
    user_pseudo_id,
    device,
    country,
    medium,
    campaign,
    NULL AS total_item_quantity,
    NULL AS event_value_in_usd,
    event_timestamp,
    previous_event_timestamp,
    user_first_touch_timestamp,
    NULL AS daily_purchase_num,
    NULL AS purchase_num,
    NULL AS purchase_num_dense_by_day
  FROM modified_raw_events
  WHERE 1=1
    AND event_name <> 'purchase'
),

combined_events_clean AS (
  SELECT * FROM non_purchase_events

  UNION ALL

  SELECT * FROM purchase_events_clean
)

SELECT * FROM combined_events_clean

)
