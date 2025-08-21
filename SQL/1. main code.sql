WITH

-- identify new sessions
t1 AS (
  SELECT *,
      TIMESTAMP_DIFF(event_timestamp, previous_event_timestamp, SECOND) AS seconds_past_previous_event,
      CASE
        WHEN 
            TIMESTAMP_DIFF(event_timestamp, previous_event_timestamp, SECOND) > 1800 -- event that happens in 30+mins starts a new session.
            OR previous_event_timestamp IS NULL
            OR device <> lag_device -- user switches device. New device = new session
        THEN 1 ELSE 0 END as is_new_session
  FROM `vt-turing-1.google_store_analytics.raw_events_view`
)

-- use cumulative sum to get global_session_id and user_session_id
,t2 AS (
  SELECT 
      *,
      SUM(is_new_session) OVER (ORDER BY user_pseudo_id, event_timestamp) AS global_session_id,
      SUM(is_new_session) OVER (PARTITION BY user_pseudo_id ORDER BY event_timestamp) AS user_session_id
  FROM t1
)

,t3 AS (
  SELECT 
      t2.*,
      MIN(event_timestamp) OVER (PARTITION BY user_pseudo_id, user_session_id) AS session_start,
      MAX(event_timestamp) OVER (PARTITION BY user_pseudo_id, user_session_id) AS session_end,
  FROM t2 
)

-- summary table on users
,user_data AS (
  SELECT
      user_pseudo_id,
      country,
      offset_hours,
      MAX(user_session_id) AS user_sessions
  FROM t3
  LEFT JOIN `vt-turing-1.google_store_analytics.time_zone_offsets` USING (country)
  GROUP BY ALL
)

-- A session can have events with multiple campaigns
-- Goal is to assign single campaign for session
,campaign_counts AS (
  SELECT 
    global_session_id,
    campaign,
    COUNT(*) as campaign_count,
    ROW_NUMBER() OVER (
      PARTITION BY global_session_id 
      ORDER BY 
        MAX(CASE WHEN campaign IN ('BlackFriday_V1', 'BlackFriday_V2', 'NewYear_V1', 'NewYear_V2', 'Holiday_V1', 'Holiday_V2', 'Data Share Promo') THEN 1 ELSE 0 END) DESC,
        COUNT(*) DESC
    ) AS row_num
  FROM t3
  GROUP BY global_session_id, campaign
)

,campaigns_assigned AS (
  SELECT
      global_session_id,
      campaign
  FROM campaign_counts
  WHERE row_num = 1
)

-- summary table on sessions
,session_data AS (
  SELECT 
      global_session_id,
      user_pseudo_id,
      --user.country,
      user_session_id,
      CASE
        WHEN user_first_touch_timestamp IS NOT NULL THEN
          CASE
              WHEN user_first_touch_timestamp < (SELECT MIN(event_timestamp) FROM `vt-turing-1.google_store_analytics.raw_events_view`) THEN 1
              WHEN user_first_touch_timestamp >= (SELECT MIN(event_timestamp) FROM `vt-turing-1.google_store_analytics.raw_events_view`) AND user_session_id = 1 THEN 0
              ELSE 1  
          END
        ELSE  -- When user_first_touch_timestamp IS NULL
          CASE
              WHEN user_session_id = 1 THEN 0  -- New user
              ELSE 1  -- Returning user
          END
      END AS is_returning_user,
      device,
      ca.campaign,

      CASE 
          WHEN ca.campaign IN ('Holiday_V1', 'Holiday_V2') THEN 'Holiday'
          WHEN ca.campaign IN ('BlackFriday_V1', 'BlackFriday_V2') THEN 'Black Friday'
          WHEN ca.campaign IN ('NewYear_V1', 'NewYear_V2') THEN 'New Year'
          WHEN ca.campaign = 'Data Share Promo' THEN 'Data Share Promo'
          ELSE 'Other'
      END AS campaign_group,

      DATE(session_start) AS session_date,
      session_start,
      session_end,
      --offset_hours,
      --DATETIME(DATETIME_ADD(session_start, INTERVAL CAST((offset_hours*3600) AS INT64) SECOND)) AS local_start,
      EXTRACT(HOUR FROM session_start) AS utc_start_hour,
      EXTRACT(HOUR FROM DATETIME_ADD(session_start, INTERVAL CAST((offset_hours*3600) AS INT64) SECOND)) AS local_start_hour,

      CASE
          WHEN EXTRACT(HOUR FROM session_start) BETWEEN 6 AND 11 THEN 'Morning'
          WHEN EXTRACT(HOUR FROM session_start) BETWEEN 12 AND 17 THEN 'Afternoon'
          WHEN EXTRACT(HOUR FROM session_start) BETWEEN 18 AND 21 THEN 'Evening'
          ELSE 'Night'
      END AS utc_time_category,

      TIMESTAMP_DIFF(session_end, session_start, SECOND) AS session_length_in_seconds,
      CASE 
          WHEN TIMESTAMP_DIFF(session_end, session_start, SECOND) <= 120 THEN 'Short'
          WHEN TIMESTAMP_DIFF(session_end, session_start, SECOND) <= 600 THEN 'Medium'
          ELSE 'Long'
      END AS session_length_category,
      CASE 
        WHEN TIMESTAMP_DIFF(session_end, session_start, SECOND) < 30 -- session lenght is less than 30secs
        OR (SUM(CASE WHEN event_name = 'page_view' THEN 1 ELSE 0 END) <= 1 AND TIMESTAMP_DIFF(session_end, session_start, SECOND) < 60) -- or session length is less than 60secs and had 1 or 0 pageviews
        THEN 1
        ELSE 0 
        END AS is_session_bounced,

      SUM(CASE 
            WHEN event_name = 'page_view' THEN 1
            WHEN event_name IN ('view_item', 'view_promotion', 'view_search_results', 'view_item_list') THEN 2
            WHEN event_name = 'add_to_cart' THEN 3
            WHEN event_name = 'add_shipping_info' THEN 4
            WHEN event_name = 'add_payment_info' THEN 5
            ELSE 0
          END) +
            COUNT(DISTINCT CASE WHEN event_name ='page_view' THEN page_title END) AS engagement_score,

      CASE 
            WHEN SUM(CASE WHEN event_name = 'page_view' THEN 1 ELSE 0 END) > 0 
            THEN TIMESTAMP_DIFF(session_end, session_start, SECOND) / SUM(CASE WHEN event_name = 'page_view' THEN 1 ELSE 0 END)
            ELSE 0 
            END AS avg_time_per_page_seconds,

      COUNT(*) AS events,
      SUM(CASE WHEN event_name = 'page_view' THEN 1 ELSE 0 END) AS page_views,
      COUNT(DISTINCT CASE WHEN event_name ='page_view' THEN page_title END) AS unique_page_views,
      SUM(CASE WHEN event_name = 'view_item' THEN 1 ELSE 0 END) AS product_views,
      SUM(CASE WHEN event_name = 'view_promotion' THEN 1 ELSE 0 END) AS promotion_views,
      SUM(CASE WHEN event_name = 'add_to_cart' THEN 1 ELSE 0 END) AS add_to_cart,
      CASE 
          WHEN MAX(CASE WHEN event_name = 'add_to_cart' THEN 1 ELSE 0 END) = 1
          AND MAX(CASE WHEN event_name = 'purchase' THEN 1 ELSE 0 END) = 0
          THEN 1
          ELSE 0
      END AS is_cart_abandoned,
      MAX(CASE WHEN event_name = 'purchase' THEN 1 ELSE 0 END) AS had_purchase,
      SUM(CASE WHEN event_name = 'purchase' THEN 1 ELSE 0 END) AS purchases,
      SUM(event_value_in_usd) as purchase_value_in_usd,

      TIMESTAMP_DIFF
                  (
                  MIN(CASE WHEN event_name = 'add_to_cart' THEN event_timestamp END),
                  session_start,
                  SECOND
                  ) AS time_to_first_add_to_cart,
      TIMESTAMP_DIFF
                  (
                  MIN(CASE WHEN event_name = 'purchase' THEN event_timestamp END),
                  session_start,
                  SECOND
                  ) AS time_to_first_purchase
  FROM t3
  LEFT JOIN user_data AS user USING (user_pseudo_id)
  LEFT JOIN campaigns_assigned AS ca USING (global_session_id)
  GROUP BY ALL
)