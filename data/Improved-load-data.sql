SET NOCOUNT ON;

--------------------------------------------------------
-- TEMP NUMBERS (REUSED EVERYWHERE)
--------------------------------------------------------
IF OBJECT_ID('tempdb..#numbers') IS NOT NULL DROP TABLE #numbers;

SELECT TOP (100000)
    ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) AS n
INTO #numbers
FROM sys.objects a
CROSS JOIN sys.objects b;


--------------------------------------------------------
-- COMPANIES (50)
--------------------------------------------------------
INSERT INTO companies (company_name, industry, company_size, created_at)
SELECT
    CONCAT('Company_', n),
    CHOOSE((n % 5) + 1,'Technology','Finance','Healthcare','Retail','Education'),
    CHOOSE((n % 3) + 1,'Small','Mid','Large'),
    DATEADD(DAY, -n * 12, CAST(GETDATE() AS DATE))
FROM #numbers
WHERE n <= 50;


--------------------------------------------------------
-- RECRUITERS (≈500)
--------------------------------------------------------
INSERT INTO recruiters (company_id, recruiter_name, role, created_at)
SELECT
    c.company_id,
    CONCAT('Recruiter_', c.company_id, '_', n.n),
    CHOOSE((n.n % 3) + 1,'Recruiter','Senior Recruiter','HR Manager'),
    DATEADD(DAY, -n.n * 6, CAST(GETDATE() AS DATE))
FROM companies c
JOIN #numbers n ON n.n <= 10;


--------------------------------------------------------
-- JOB POSTINGS (≈600)
--------------------------------------------------------
INSERT INTO job_postings
(company_id, job_title, department, location, posted_date, job_status)
SELECT
    c.company_id,
    CHOOSE((n.n % 6) + 1,
        'Software Engineer','Data Analyst','Product Manager',
        'Sales Executive','HR Executive','Operations Manager'),
    CHOOSE((n.n % 5) + 1,'Engineering','Analytics','Product','Sales','Operations'),
    CHOOSE((n.n % 5) + 1,'Bangalore','Mumbai','Delhi','Hyderabad','Remote'),
    DATEADD(DAY, -n.n * 4, CAST(GETDATE() AS DATE)),
    CASE WHEN n.n % 4 = 0 THEN 'Closed' ELSE 'Open' END
FROM companies c
JOIN #numbers n ON n.n <= 12;


--------------------------------------------------------
-- CANDIDATES (20,000)
--------------------------------------------------------
INSERT INTO candidates
(candidate_name, email, experience_years, source)
SELECT
    CONCAT('Candidate_', n),
    CONCAT('candidate', n, '@mail.com'),
    n % 12,
    CHOOSE((n % 5) + 1,'LinkedIn','Naukri','Referral','Career Page','Indeed')
FROM #numbers
WHERE n <= 20000;


--------------------------------------------------------
-- APPLICATIONS (50,000) – NON-FLAT FUNNEL
--------------------------------------------------------
INSERT INTO applications
(candidate_id, job_id, recruiter_id, applied_date, current_status)
SELECT TOP (50000)
    c.candidate_id,
    j.job_id,
    r.recruiter_id,
    DATEADD(
        DAY,
        -(ABS(CHECKSUM(NEWID())) % (60 + (j.job_id % 40))),
        CAST(GETDATE() AS DATE)
    ),
    CASE
        WHEN x.r < 50 THEN 'Rejected'
        WHEN x.r < 75 THEN 'Interviewed'
        WHEN x.r < 90 THEN 'Offered'
        ELSE 'Hired'
    END
FROM candidates c
JOIN job_postings j
    ON c.candidate_id % 7 = j.job_id % 7
JOIN recruiters r
    ON r.company_id = j.company_id
CROSS APPLY (SELECT ABS(CHECKSUM(NEWID())) % 100 AS r) x;


--------------------------------------------------------
-- INTERVIEWS (MULTI-ROUND WITH DROP-OFF)
--------------------------------------------------------
INSERT INTO interviews
(application_id, round_number, interview_date, result)
SELECT
    a.application_id,
    v.round_number,
    DATEADD(
        DAY,
        v.round_number * (3 + (a.job_id % 6)),
        a.applied_date
    ),
    CASE
        WHEN ABS(CHECKSUM(NEWID())) % 100 <
             CASE
                 WHEN v.round_number = 1 THEN 75
                 WHEN v.round_number = 2 THEN 45
                 ELSE 25
             END
        THEN 'Pass'
        ELSE 'Fail'
    END
FROM applications a
JOIN (VALUES (1),(2),(3)) v(round_number)
    ON a.current_status IN ('Interviewed','Offered','Hired');


--------------------------------------------------------
-- REMOVE INVALID FUTURE ROUNDS AFTER FAIL
--------------------------------------------------------
;WITH FailPoint AS (
    SELECT
        application_id,
        MIN(round_number) AS fail_round
    FROM interviews
    WHERE result = 'Fail'
    GROUP BY application_id
)
DELETE i
FROM interviews i
JOIN FailPoint f
  ON i.application_id = f.application_id
 AND i.round_number > f.fail_round;


--------------------------------------------------------
-- OFFERS (REALISTIC SALARY + ACCEPTANCE)
--------------------------------------------------------
INSERT INTO offers
(application_id, offer_date, offered_salary, offer_status)
SELECT
    a.application_id,
    DATEADD(DAY, 7 + (a.job_id % 15), a.applied_date),
    400000 +
    ((a.job_id % 5) * 200000) +
    (ABS(CHECKSUM(NEWID())) % 250000),
    CASE
        WHEN ABS(CHECKSUM(NEWID())) % 100 < 65 THEN 'Accepted'
        ELSE 'Rejected'
    END
FROM applications a
WHERE a.current_status IN ('Offered','Hired');


--------------------------------------------------------
-- STATUS CONSISTENCY FIX
--------------------------------------------------------
UPDATE a
SET current_status = 'Rejected'
FROM applications a
WHERE EXISTS (
    SELECT 1
    FROM interviews i
    WHERE i.application_id = a.application_id
      AND i.result = 'Fail'
);
