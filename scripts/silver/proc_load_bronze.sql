/*
===============================================================================
Stored Procedure : Load Silver Layer (Bronze -> Silver)
===============================================================================
Script Purpose:
    This stored procedure performs the ETL (Extract, Transform, Load) process
    to populate the 'silver' schema tables from the 'bronze' schema.

Actions Performed:
    - Truncates all Silver layer tables before loading (full refresh).
    - Cleans, deduplicates, standardizes, and validates data from Bronze.
    - Tracks load duration for each table and the overall batch.

Usage Example:
    EXEC silver.load_silver;
===============================================================================
*/

CREATE OR ALTER PROCEDURE silver.load_silver
AS
BEGIN
    DECLARE
        @start_time       DATETIME,
        @end_time         DATETIME,
        @batch_start_time DATETIME,
        @batch_end_time   DATETIME;

    BEGIN TRY
        SET @batch_start_time = GETDATE();

        PRINT '================================================';
        PRINT 'Loading Silver Layer';
        PRINT '================================================';

        /*
        =======================================================================
                                    CRM TABLES
        =======================================================================
        */
        PRINT '------------------------------------------------';
        PRINT 'Loading CRM Tables';
        PRINT '------------------------------------------------';

        /*
        -----------------------------------------------------------------------
        Table       : silver.crm_cust_info
        Source      : bronze.crm_cust_info
        Transform   : - Filters out NULL cst_id.
                      - Deduplicates by keeping the latest cst_create_date.
                      - Trims whitespace from names and keys.
                      - Standardizes marital status & gender codes.
        -----------------------------------------------------------------------
        */
        SET @start_time = GETDATE();
        PRINT '>> Truncating Table: silver.crm_cust_info';
        TRUNCATE TABLE silver.crm_cust_info;
        PRINT '>> Inserting Data Into: silver.crm_cust_info';

        INSERT INTO silver.crm_cust_info (
            cst_id,
            cst_key,
            cst_firstname,
            cst_lastname,
            cst_marital_status,
            cst_gndr,
            cst_create_date
        )
        SELECT 
            t.cst_id,
            TRIM(t.cst_key) AS cst_key,
            TRIM(t.cst_firstname) AS cst_firstname,
            TRIM(t.cst_lastname) AS cst_lastname,
            CASE UPPER(TRIM(t.cst_marital_status))
                WHEN 'M' THEN 'Married'
                WHEN 'S' THEN 'Single'
                ELSE 'n/a'
            END AS cst_marital_status,
            CASE UPPER(TRIM(t.cst_gndr))
                WHEN 'M' THEN 'Male'
                WHEN 'F' THEN 'Female'
                ELSE 'n/a'
            END AS cst_gndr,
            t.cst_create_date
        FROM (
            SELECT 
                *,
                ROW_NUMBER() OVER (PARTITION BY cci.cst_id ORDER BY cci.cst_create_date DESC) AS flag_last
            FROM bronze.crm_cust_info cci
            WHERE cci.cst_id IS NOT NULL
        ) t
        WHERE t.flag_last = 1;

        SET @end_time = GETDATE();
        PRINT '>> Load Duration: ' + CAST(DATEDIFF(SECOND, @start_time, @end_time) AS NVARCHAR(20)) + ' seconds';
        PRINT '>> -------------';

        /*
        -----------------------------------------------------------------------
        Table       : silver.crm_prd_info
        Source      : bronze.crm_prd_info
        Transform   : - Splits prd_key into cat_id (ERP format) & clean prd_key.
                      - Replaces NULL prd_cost with 0.
                      - Standardizes prd_line codes into descriptive names.
                      - Derives prd_end_dt using LEAD() - 1 day.
        -----------------------------------------------------------------------
        */
        SET @start_time = GETDATE();
        PRINT '>> Truncating Table: silver.crm_prd_info';
        TRUNCATE TABLE silver.crm_prd_info;
        PRINT '>> Inserting Data Into: silver.crm_prd_info';

        INSERT INTO silver.crm_prd_info (
            prd_id,
            cat_id,
            prd_key,
            prd_nm,
            prd_cost,
            prd_line,
            prd_start_dt,
            prd_end_dt
        )
        SELECT 
            cpi.prd_id,
            REPLACE(SUBSTRING(cpi.prd_key, 1, 5), '-', '_') AS cat_id,
            SUBSTRING(cpi.prd_key, 7, LEN(cpi.prd_key)) AS prd_key,
            cpi.prd_nm,
            ISNULL(cpi.prd_cost, 0) AS prd_cost,
            CASE UPPER(TRIM(cpi.prd_line))
                WHEN 'M' THEN 'Mountain'
                WHEN 'R' THEN 'Road'
                WHEN 'S' THEN 'Other Sales'
                WHEN 'T' THEN 'Touring'
                ELSE 'n/a'
            END AS prd_line,
            CAST(cpi.prd_start_dt AS DATE) AS prd_start_dt,
            CAST(LEAD(cpi.prd_start_dt) OVER (PARTITION BY cpi.prd_key ORDER BY cpi.prd_start_dt) - 1 AS DATE) AS prd_end_dt
        FROM bronze.crm_prd_info cpi;

        SET @end_time = GETDATE();
        PRINT '>> Load Duration: ' + CAST(DATEDIFF(SECOND, @start_time, @end_time) AS NVARCHAR(20)) + ' seconds';
        PRINT '>> -------------';

        /*
        -----------------------------------------------------------------------
        Table       : silver.crm_sales_details
        Source      : bronze.crm_sales_details
        Transform   : - Converts valid YYYYMMDD integer dates to DATE (else NULL).
                      - Recomputes invalid/NULL sls_sales (qty * |price|).
                      - Safely recomputes invalid/NULL sls_price via NULLIF.
        -----------------------------------------------------------------------
        */
        SET @start_time = GETDATE();
        PRINT '>> Truncating Table: silver.crm_sales_details';
        TRUNCATE TABLE silver.crm_sales_details;
        PRINT '>> Inserting Data Into: silver.crm_sales_details';

        INSERT INTO silver.crm_sales_details (
            sls_ord_num,
            sls_prd_key,
            sls_cust_id,
            sls_order_dt,
            sls_ship_dt,
            sls_due_dt,
            sls_sales,
            sls_quantity,
            sls_price
        )
        SELECT
            sls_ord_num,
            sls_prd_key,
            sls_cust_id,
            CASE 
                WHEN sls_order_dt <= 0 OR LEN(sls_order_dt) != 8 THEN NULL
                ELSE CAST(CAST(sls_order_dt AS VARCHAR(8)) AS DATE)
            END AS sls_order_dt,
            CASE 
                WHEN sls_ship_dt <= 0 OR LEN(sls_ship_dt) != 8 THEN NULL
                ELSE CAST(CAST(sls_ship_dt AS VARCHAR(8)) AS DATE)
            END AS sls_ship_dt,
            CASE 
                WHEN sls_due_dt <= 0 OR LEN(sls_due_dt) != 8 THEN NULL
                ELSE CAST(CAST(sls_due_dt AS VARCHAR(8)) AS DATE)
            END AS sls_due_dt,
            CASE 
                WHEN sls_sales IS NULL OR sls_sales <= 0 OR sls_sales != sls_quantity * ABS(sls_price)
                THEN sls_quantity * ABS(sls_price)
                ELSE sls_sales 
            END AS sls_sales,
            sls_quantity,
            CASE
                WHEN sls_price IS NULL OR sls_price <= 0 OR sls_price != sls_sales / NULLIF(sls_quantity, 0)
                THEN sls_sales / NULLIF(sls_quantity, 0)
                ELSE sls_price 
            END AS sls_price
        FROM bronze.crm_sales_details;

        SET @end_time = GETDATE();
        PRINT '>> Load Duration: ' + CAST(DATEDIFF(SECOND, @start_time, @end_time) AS NVARCHAR(20)) + ' seconds';
        PRINT '>> -------------';

        /*
        =======================================================================
                                    ERP TABLES
        =======================================================================
        */
        PRINT '------------------------------------------------';
        PRINT 'Loading ERP Tables';
        PRINT '------------------------------------------------';

        /*
        -----------------------------------------------------------------------
        Table       : silver.erp_cust_az12
        Source      : bronze.erp_cust_az12
        Transform   : - Removes 'NAS' prefix from cid to match CRM keys.
                      - Nullifies unrealistic birthdates (< 1930 or future).
                      - Standardizes gender values to 'Male', 'Female', 'n/a'.
        -----------------------------------------------------------------------
        */
        SET @start_time = GETDATE();
        PRINT '>> Truncating Table: silver.erp_cust_az12';
        TRUNCATE TABLE silver.erp_cust_az12;
        PRINT '>> Inserting Data Into: silver.erp_cust_az12';

        INSERT INTO silver.erp_cust_az12 (cid, bdate, gen)
        SELECT
            CASE 
                WHEN eca.cid LIKE 'NAS%' THEN SUBSTRING(eca.cid, 4, LEN(eca.cid))
                ELSE eca.cid
            END AS cid,
            CASE 
                WHEN eca.bdate < '1930-01-01' OR eca.bdate > GETDATE() THEN NULL 
                ELSE eca.bdate 
            END AS bdate,
            CASE 
                WHEN UPPER(TRIM(eca.gen)) IN ('MALE', 'M') THEN 'Male'
                WHEN UPPER(TRIM(eca.gen)) IN ('FEMALE', 'F') THEN 'Female'
                ELSE 'n/a'
            END AS gen
        FROM bronze.erp_cust_az12 eca;

        SET @end_time = GETDATE();
        PRINT '>> Load Duration: ' + CAST(DATEDIFF(SECOND, @start_time, @end_time) AS NVARCHAR(20)) + ' seconds';
        PRINT '>> -------------';

        /*
        -----------------------------------------------------------------------
        Table       : silver.erp_loc_a101
        Source      : bronze.erp_loc_a101
        Transform   : - Removes hyphens from cid to match CRM keys.
                      - Strips hidden line endings (CHAR(13)/CHAR(10)).
                      - Normalizes country codes ('DE', 'US', 'USA') & blanks.
        -----------------------------------------------------------------------
        */
        SET @start_time = GETDATE();
        PRINT '>> Truncating Table: silver.erp_loc_a101';
        TRUNCATE TABLE silver.erp_loc_a101;
        PRINT '>> Inserting Data Into: silver.erp_loc_a101';

        INSERT INTO silver.erp_loc_a101 (cid, cntry)
        SELECT
            REPLACE(ela.cid, '-', '') AS cid,
            CASE 
                WHEN UPPER(TRIM(REPLACE(REPLACE(ela.cntry, CHAR(13), ''), CHAR(10), ''))) = 'DE' THEN 'Germany'
                WHEN UPPER(TRIM(REPLACE(REPLACE(ela.cntry, CHAR(13), ''), CHAR(10), ''))) IN ('US', 'USA') THEN 'United States'
                WHEN TRIM(REPLACE(REPLACE(ela.cntry, CHAR(13), ''), CHAR(10), '')) = '' OR ela.cntry IS NULL THEN 'n/a'
                ELSE TRIM(REPLACE(REPLACE(ela.cntry, CHAR(13), ''), CHAR(10), ''))
            END AS cntry
        FROM bronze.erp_loc_a101 ela;

        SET @end_time = GETDATE();
        PRINT '>> Load Duration: ' + CAST(DATEDIFF(SECOND, @start_time, @end_time) AS NVARCHAR(20)) + ' seconds';
        PRINT '>> -------------';

        /*
        -----------------------------------------------------------------------
        Table       : silver.erp_px_cat_g1v2
        Source      : bronze.erp_px_cat_g1v2
        Transform   : - Direct full-refresh load of clean category attributes.
        -----------------------------------------------------------------------
        */
        SET @start_time = GETDATE();
        PRINT '>> Truncating Table: silver.erp_px_cat_g1v2';
        TRUNCATE TABLE silver.erp_px_cat_g1v2;
        PRINT '>> Inserting Data Into: silver.erp_px_cat_g1v2';

        INSERT INTO silver.erp_px_cat_g1v2 (id, cat, subcat, maintenance)
        SELECT
            id,
            cat,
            subcat,
            maintenance
        FROM bronze.erp_px_cat_g1v2;

        SET @end_time = GETDATE();
        PRINT '>> Load Duration: ' + CAST(DATEDIFF(SECOND, @start_time, @end_time) AS NVARCHAR(20)) + ' seconds';
        PRINT '>> -------------';

        -- Batch Summary
        SET @batch_end_time = GETDATE();
        PRINT '================================================';
        PRINT 'Loading Silver Layer is Completed';
        PRINT '   - Total Load Duration: ' + CAST(DATEDIFF(SECOND, @batch_start_time, @batch_end_time) AS NVARCHAR(20)) + ' seconds';
        PRINT '================================================';
    END TRY
    BEGIN CATCH
        PRINT '================================================';
        PRINT 'ERROR OCCURRED DURING LOADING SILVER LAYER';
        PRINT 'Error Name / Number : ' + CAST(ERROR_NUMBER() AS NVARCHAR(20));
        PRINT 'Error Severity      : ' + CAST(ERROR_SEVERITY() AS NVARCHAR(20));
        PRINT 'Error State         : ' + CAST(ERROR_STATE() AS NVARCHAR(20));
        PRINT 'Error Line          : ' + CAST(ERROR_LINE() AS NVARCHAR(20));
        PRINT 'Error Message       : ' + ERROR_MESSAGE();
        PRINT '================================================';
    END CATCH
END;

