# Marketing Analytics Dashboard

![SQL](https://img.shields.io/badge/SQL-025E8C?style=for-the-badge&logo=microsoft-sql-server&logoColor=white)
![Tableau](https://img.shields.io/badge/Tableau-E97627?style=for-the-badge&logo=tableau&logoColor=white)
![PowerPoint](https://img.shields.io/badge/Microsoft_PowerPoint-B7472A?style=for-the-badge&logo=microsoft-powerpoint&logoColor=white)
![Figma](https://img.shields.io/badge/Figma-F24E1E?style=for-the-badge&logo=figma&logoColor=white)
![Business Intelligence](https://img.shields.io/badge/BI-5576C4?style=for-the-badge)
![Analytics](https://img.shields.io/badge/Analytics-4682B4?style=for-the-badge)

*An end-to-end marketing analytics project that transforms raw web event data into an interactive dashboard, providing a comprehensive overview of campaign performance and user engagement for the Google Merchandise Store.*

## 🔗 Quick Links

* ➡️ [**View the Interactive Dashboard on Tableau Public**]([your-link-here](https://public.tableau.com/app/profile/vytautas.tu/viz/Marketingcampaignanalytics/DB))
* 💼 **[Explore my Full Tableau Portfolio](https://public.tableau.com/app/profile/vytautas.tu)**

* 📄 [**View the Project Presentation**](presentation/ma-presentation.pdf)


---

## 🎯 Business Problem & Objectives

Effective marketing requires a deep understanding of which campaigns are driving valuable user engagement and which are underperforming. The Google Merchandise Store needed a way to move beyond simple traffic metrics and analyze the true impact of their marketing efforts on user behavior and financial returns.

The primary objectives of this project were:

* **Analyze Campaign ROI:** Determine the financial performance and return on investment (ROI) for key marketing campaigns (Black Friday, Holiday, New Year, etc.).

* **Understand User Engagement:** Go beyond page views to measure deeper engagement metrics like bounce rate, purchase rate, and session duration.

* **Identify Behavioral Patterns:** Analyze user activity across different days of the week to identify peak engagement periods.

* **Provide a Centralized View:** Consolidate all key marketing metrics into a single, interactive dashboard for easy analysis by stakeholders.

---

<br>

![Dashboard Preview](images/marketing-db-image.png)

<br>

## ⭐ Project Overview

This project provides a comprehensive analysis of web traffic and marketing campaign performance over a three-month period. The core of the project involved a complex data engineering task: transforming raw, event-level data into meaningful, session-based metrics.

The final deliverable is an interactive Tableau dashboard that allows users to:
* **Compare Campaign Performance:** Dynamically compare key metrics like ROI, bounce rate, and purchase rate across different marketing campaigns.
* **Analyze Daily Trends:** Visualize user activity and engagement patterns for each day of the week.
* **Explore User Behavior:** Use a scatter plot to analyze the relationship between different engagement metrics (e.g., Engagement Score vs. Purchase Rate).
* **Export Data & Visuals:** Download key insights as PDF or PNG files directly from the dashboard.

## 🛠️ Key Features & Functionality

* **Dynamic Metric Comparison:** A scatter plot allows users to select any two metrics for the X and Y axes, enabling flexible analysis of the relationship between different engagement and performance indicators.

    ![scatter](images/scatter.png)

* **Daily Performance Heatmap:** A heatmap visualizes user activity (e.g., sessions, bounce rate) for each day of the week and month, making it easy to spot trends and peak periods.
  
    ![heatmap](images/heatmap.png)

* **Comprehensive Summary Table:** A detailed summary table provides a complete financial and engagement overview for each campaign, including calculated fields like ROI, ROAS, and cart abandonment rate.
  
    ![table](images/summary-table.png)
    
* **Interactive Filtering:** Users can filter the entire dashboard by marketing campaign, country, and session type to drill down into specific segments.
  
    ![filter](images/filter.png)

## 💡 Key Insights & Findings

The analysis uncovered several critical, data-driven insights that can directly inform future marketing strategy.

#### 1. Not All Campaigns Are Created Equal
* **Insight:** The **Black Friday** and **Holiday** campaigns were highly successful, delivering a positive ROI of **110%** and **129%** respectively. In contrast, the **New Year** and **Data Share Promo** campaigns resulted in a negative ROI.
* **Recommendation:** Double down on the strategies used in the Black Friday and Holiday campaigns. Re-evaluate or discontinue the New Year and Data Share Promo campaigns to optimize marketing spend.

#### 2. Black Friday Drives Unmatched Engagement
* **Insight:** The Black Friday campaign was a clear outlier in performance, boasting the lowest bounce rate (**14.7%**), the highest purchase rate (**32.4%**), and an engagement score **7 times higher** than general website traffic.
* **Recommendation:** Analyze the specific offers, messaging, and audience targeting of the Black Friday campaign to create a blueprint for future high-engagement promotions.

#### 3. Weekdays are Prime Time for Engagement
* **Insight:** User activity, engagement, and revenue per session are consistently higher on weekdays compared to weekends.
* **Recommendation:** Schedule and concentrate marketing efforts—such as email newsletters and ad spend—during the weekdays to maximize reach and impact.

## 🗄️ Methodology: The Power of Sessionization

The raw data for this project consisted of individual user events. To perform a meaningful analysis, these events had to be grouped into "sessions." A session is a collection of user interactions on a website within a given timeframe. This complex data transformation was performed entirely in SQL.

The methodology involved:
1.  **Defining a Session:** A new session was identified whenever a user's activity had a gap of **30 minutes or more**, or if the user switched devices.
2.  **Creating Session-Based Metrics:** Using SQL window functions, numerous session-level metrics were engineered from the event data. This included complex calculated fields like:
    * **Bounce Rate:** A session was flagged as "bounced" if it was shorter than 30 seconds or had one or fewer page views within 60 seconds.
    * **Engagement Score:** A custom weighted score was created, assigning different values to various user actions (e.g., `add_to_cart` was worth more than `page_view`).
3.  **Campaign Attribution:** A logic was built to assign each session to a single, primary marketing campaign, even if multiple campaign tags were present within the session's events.

### SQL Code

```sql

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

-- get a session start and end for each user and session_id combination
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
```

---

## 💻 Tech Stack

* **Data Transformation (ETL):** SQL (Google BigQuery)

* **Data Visualization & BI:** Tableau
  
* **Dashboard design:** Figma

* **Presentation:** Microsoft PowerPoint
