/* =====================================================================================
   HireFlow – End-to-End Hiring Analytics & KPI Framework
   -------------------------------------------------------------------------------------
   This SQL file contains production-style analytics queries built on a SaaS hiring
   platform dataset. The queries focus on funnel conversion, time-to-hire, recruiter
   productivity, source effectiveness, job demand-supply mismatch, and compensation
   impact. Designed for SQL Server and analytics-focused use cases.
   ===================================================================================== */


--------------------------------------------------------------------------------------------------------------------------------------------------------------------
-- 1. Hiring Funnel & Conversion KPIs
--------------------------------------------------------------------------------------------------------------------------------------------------------------------

    -- What percentage of applications move from Applied → Interviewed → Offered → Hired?
    WITH Funnel_Stages AS (
        SELECT
            COUNT(*) AS applied,
            SUM(CASE 
                    WHEN current_status IN ('Interviewed', 'Offered', 'Hired') 
                    THEN 1 ELSE 0 
                END) AS interviewed,
            SUM(CASE 
                    WHEN current_status IN ('Offered', 'Hired') 
                    THEN 1 ELSE 0 
                END) AS offered,
            SUM(CASE 
                    WHEN current_status = 'Hired' 
                    THEN 1 ELSE 0 
                END) AS hired
        FROM applications
    )
    SELECT
        CONCAT(ROUND(CAST(interviewed AS FLOAT) / NULLIF(applied, 0) * 100, 2),'%') AS applied_to_interviewed,
        CONCAT(ROUND(CAST(offered AS FLOAT) / NULLIF(interviewed, 0) * 100, 2),'%') AS interviewed_to_offered,
        CONCAT(ROUND(CAST(hired AS FLOAT) / NULLIF(offered, 0) * 100, 2),'%') AS offered_to_hired 
    FROM Funnel_Stages;


    -- Which job roles have the highest and lowest hire conversion rates?
    WITH Role_Funnel AS (
        SELECT
            j.job_title AS job_role,
            COUNT(*) AS total_applications,
            SUM(CASE WHEN a.current_status = 'Hired' THEN 1 ELSE 0 END) AS total_hired
        FROM applications a
        JOIN job_postings j
            ON a.job_id = j.job_id
        GROUP BY j.job_title
    ),
    Role_Conversion AS (
        SELECT
            job_role,
            total_applications,
            total_hired,
            CAST(total_hired AS FLOAT) / NULLIF(total_applications, 0) AS hire_conversion_rate
        FROM Role_Funnel
    )
    SELECT
        job_role,
        total_applications,
        total_hired,
        hire_conversion_rate,
        CASE
            WHEN hire_conversion_rate = MAX(hire_conversion_rate) OVER ()
                THEN 'Highest Hire Conversion'
            WHEN hire_conversion_rate = MIN(hire_conversion_rate) OVER ()
                THEN 'Lowest Hire Conversion'
            ELSE 'Average'
        END AS conversion_category
    FROM Role_Conversion
    ORDER BY hire_conversion_rate DESC;


    -- What is the average number of interview rounds before a hire?
    WITH interview_efficiency AS (
        SELECT  
            i.application_id,
            a.current_status,
            COUNT(i.round_number) AS total_interviews
        FROM interviews AS i
        JOIN applications AS a
            ON i.application_id = a.application_id
        WHERE current_status = 'Hired'
        GROUP BY i.application_id, a.current_status
    )
    SELECT
        AVG(CAST(total_interviews AS FLOAT)) AS avg_interviews
    FROM interview_efficiency;


    -- At which interview round do most candidates drop off?
    WITH funnel_leakage AS (
        SELECT 
            round_number,
            COUNT(DISTINCT application_id) AS candidates_reached
        FROM interviews
        GROUP BY round_number
    )
    SELECT
        round_number,
        candidates_reached,
        LAG(candidates_reached) OVER(ORDER BY round_number) - candidates_reached AS dropped_candidates
    FROM funnel_leakage
    ORDER BY round_number;



--------------------------------------------------------------------------------------------------------------------------------------------------------------------
-- 2. Time-Based Performance KPIs (TAT)
--------------------------------------------------------------------------------------------------------------------------------------------------------------------

    -- What is the average time to hire (application date → offer date)?
    WITH time_to_hire AS (
        SELECT  
            a.application_id,
            DATEDIFF(DAY,a.applied_date,o.offer_date) AS time_to_hire,
            a.current_status
        FROM applications AS a
        JOIN offers AS o
            ON a.application_id = o.application_id
        WHERE a.current_status = 'Offered'
    )
    SELECT 
        AVG(time_to_hire) AS avg_time_to_hire
    FROM time_to_hire;


    -- Which companies take the longest to close positions?
    WITH time_to_hire AS (
        SELECT
            a.recruiter_id,
            r.company_id,
            a.application_id,
            DATEDIFF(DAY,a.applied_date,o.offer_date) AS time_to_hire,
            a.current_status
        FROM applications AS a
        JOIN offers AS o
            ON a.application_id = o.application_id
        JOIN recruiters AS r
            ON r.recruiter_id = a.recruiter_id
        WHERE a.current_status = 'Offered'
    )
    SELECT
        c.company_name,
        t.time_to_hire
    FROM time_to_hire AS t
    JOIN companies AS c
        ON t.company_id = c.company_id;


    -- How does time-to-hire vary by job department or role?
    WITH time_to_hire AS (
        SELECT
            a.recruiter_id,
            r.company_id,
            a.application_id,
            DATEDIFF(DAY,a.applied_date,o.offer_date) AS time_to_hire,
            a.current_status
        FROM applications AS a
        JOIN offers AS o
            ON a.application_id = o.application_id
        JOIN recruiters AS r
            ON r.recruiter_id = a.recruiter_id
        WHERE a.current_status = 'Offered'
    )
    SELECT
        j.department,
        AVG(t.time_to_hire) AS avg_time_to_hire
    FROM time_to_hire AS t
    JOIN job_postings AS j
        ON t.company_id = j.company_id
    GROUP BY j.department;



--------------------------------------------------------------------------------------------------------------------------------------------------------------------
-- 3. Recruiter Productivity KPIs
--------------------------------------------------------------------------------------------------------------------------------------------------------------------

    -- How many applications does each recruiter handle per month?
    SELECT 
        MONTH(a.applied_date) AS month,
        a.recruiter_id,
        r.recruiter_name,
        COUNT(DISTINCT a.application_id) AS total_applications
    FROM applications AS a
    LEFT JOIN recruiters AS r
        ON a.recruiter_id = r.recruiter_id
    GROUP BY MONTH(a.applied_date), a.recruiter_id, r.recruiter_name
    ORDER BY a.recruiter_id, MONTH(a.applied_date);


    -- Which recruiters have the highest hire conversion rate?
    WITH hire_conversion AS (
        SELECT  
            recruiter_id,
            COUNT(current_status) AS applied,
            SUM(CASE WHEN current_status = 'Hired' THEN 1 ELSE 0 END) AS hired
        FROM applications
        GROUP BY recruiter_id
    )
    SELECT 
        h.recruiter_id,
        r.recruiter_name,
        h.applied,
        h.hired,
        CONCAT(ROUND((CAST(h.hired AS FLOAT)/NULLIF(h.applied,0)),2),'%') AS hire_conversion_rate
    FROM hire_conversion AS h
    LEFT JOIN recruiters AS r
        ON h.recruiter_id = r.recruiter_id
    WHERE CAST(h.hired AS FLOAT)/NULLIF(h.applied,0) = (
        SELECT MAX(CAST(hired AS FLOAT)/NULLIF(applied,0)) FROM hire_conversion
    );


    -- Correlation between recruiter workload and hiring success
    WITH capacity_vs_performance AS (
        SELECT  
            recruiter_id,
            COUNT(current_status) AS applied,
            SUM(CASE WHEN current_status = 'Hired' THEN 1 ELSE 0 END) AS hired
        FROM applications
        GROUP BY recruiter_id
    )
    SELECT
        recruiter_id,
        applied AS total_applications_handled,
        CONCAT(ROUND((CAST(hired AS FLOAT)/NULLIF(applied,0)),2),'%') AS hire_conversion_rate
    FROM capacity_vs_performance;



--------------------------------------------------------------------------------------------------------------------------------------------------------------------
-- 4. Candidate Source Effectiveness
--------------------------------------------------------------------------------------------------------------------------------------------------------------------

    -- Which candidate source produces the highest hiring rate?
    WITH source_quality AS (
        SELECT 
            c.source,
            COUNT(*) AS applied,
            SUM(CASE WHEN current_status = 'Hired' THEN 1 ELSE 0 END) AS hired
        FROM applications AS a
        LEFT JOIN candidates AS c
            ON a.candidate_id = c.candidate_id
        GROUP BY c.source
    )
    SELECT 
        source,
        ROUND(CAST(hired AS FLOAT)/NULLIF(applied,0),2) AS hiring_rate
    FROM source_quality;


    -- Which source has the fastest average time to hire?
    SELECT 
        c.source,
        AVG(DATEDIFF(DAY,a.applied_date,o.offer_date)) AS avg_hire_time
    FROM applications AS a
    INNER JOIN offers AS o
        ON a.application_id = o.application_id
    LEFT JOIN candidates AS c
        ON a.candidate_id = c.candidate_id
    GROUP BY c.source
    ORDER BY avg_hire_time;



--------------------------------------------------------------------------------------------------------------------------------------------------------------------
-- 5. Job & Demand KPIs
--------------------------------------------------------------------------------------------------------------------------------------------------------------------

    -- Which job locations have the highest open roles but lowest hires?
    SELECT
        j.location,
        COUNT(DISTINCT j.job_id) AS open_roles,
        COUNT(DISTINCT CASE WHEN o.offer_status = 'Accepted' THEN j.job_id END) AS roles_filled
    FROM job_postings j
    LEFT JOIN applications a
        ON j.job_id = a.job_id
    LEFT JOIN offers o
        ON a.application_id = o.application_id
    WHERE j.job_status = 'Open'
    GROUP BY j.location
    ORDER BY open_roles DESC, roles_filled ASC;


    -- What percentage of job postings remain open beyond 60 days?
    SELECT
        CAST(
            COUNT(CASE 
                WHEN j.job_status = 'Open'
                 AND DATEDIFF(DAY, j.posted_date, GETDATE()) > 60
                THEN 1
            END) AS FLOAT
        ) / COUNT(*) * 100 AS pct_open_beyond_60_days
    FROM job_postings j;



--------------------------------------------------------------------------------------------------------------------------------------------------------------------
-- 6. Compensation & Offer KPIs
--------------------------------------------------------------------------------------------------------------------------------------------------------------------

    -- Does higher offered salary improve offer acceptance rate?
    WITH salary_buckets AS (
        SELECT
            o.offer_id,
            o.offer_status,
            o.offered_salary,
            CASE
                WHEN o.offered_salary < 800000 THEN 'Low'
                WHEN o.offered_salary < 1200000 THEN 'Medium'
                ELSE 'High'
            END AS salary_bucket
        FROM offers o
    )
    SELECT
        salary_bucket,
        COUNT(*) AS total_offers,
        COUNT(CASE WHEN offer_status = 'Accepted' THEN 1 END) AS accepted_offers,
        CAST(
            COUNT(CASE WHEN offer_status = 'Accepted' THEN 1 END) AS FLOAT
        ) / COUNT(*) AS acceptance_rate
    FROM salary_buckets
    GROUP BY salary_bucket
    ORDER BY salary_bucket;
