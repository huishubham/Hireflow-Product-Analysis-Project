CREATE DATABASE HireFlow
/*===================================================================================================================================================================
DDL Queries: Creating Tables
===================================================================================================================================================================*/
CREATE TABLE companies (
    company_id INT IDENTITY(1,1) PRIMARY KEY,
    company_name VARCHAR(100),
    industry VARCHAR(50),
    company_size VARCHAR(20),
    created_at DATE
);

CREATE TABLE recruiters (
    recruiter_id INT IDENTITY(1,1) PRIMARY KEY,
    company_id INT,
    recruiter_name VARCHAR(100),
    role VARCHAR(50),
    created_at DATE,
    FOREIGN KEY (company_id) REFERENCES companies(company_id)
);

CREATE TABLE job_postings (
    job_id INT IDENTITY(1,1) PRIMARY KEY,
    company_id INT,
    job_title VARCHAR(100),
    department VARCHAR(50),
    location VARCHAR(50),
    posted_date DATE,
    job_status VARCHAR(20),
    FOREIGN KEY (company_id) REFERENCES companies(company_id)
);

CREATE TABLE candidates (
    candidate_id INT IDENTITY(1,1) PRIMARY KEY,
    candidate_name VARCHAR(100),
    email VARCHAR(100),
    experience_years INT,
    source VARCHAR(50)
);

CREATE TABLE applications (
    application_id INT IDENTITY(1,1) PRIMARY KEY,
    candidate_id INT,
    job_id INT,
    recruiter_id INT,
    applied_date DATE,
    current_status VARCHAR(30),
    FOREIGN KEY (candidate_id) REFERENCES candidates(candidate_id),
    FOREIGN KEY (job_id) REFERENCES job_postings(job_id),
    FOREIGN KEY (recruiter_id) REFERENCES recruiters(recruiter_id)
);

CREATE TABLE interviews (
    interview_id INT IDENTITY(1,1) PRIMARY KEY,
    application_id INT,
    round_number INT,
    interview_date DATE,
    result VARCHAR(20),
    FOREIGN KEY (application_id) REFERENCES applications(application_id)
);

CREATE TABLE offers (
    offer_id INT IDENTITY(1,1) PRIMARY KEY,
    application_id INT,
    offer_date DATE,
    offered_salary INT,
    offer_status VARCHAR(20),
    FOREIGN KEY (application_id) REFERENCES applications(application_id)
);


