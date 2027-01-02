/*
===============================================================================
Script Name   : Data Quality Checks - silver.crm_cust_info
Description   : Validates data integrity, formatting, standardization, and 
                date validity after loading silver.crm_cust_info.
===============================================================================
*/

-- 1) Check for duplicates in Primary Key (cst_id)
-- Expectation: No results
SELECT 
	cci.cst_id,
	count(*) dp_check
FROM silver.crm_cust_info cci 
GROUP BY cci.cst_id
HAVING count(*) > 1

-- 2) Check for unwanted leading/trailing spaces in string columns
-- Expectation: No results
SELECT * FROM silver.crm_cust_info cci 
WHERE cci.cst_firstname != TRIM(cci.cst_firstname)

SELECT * FROM silver.crm_cust_info cci 
WHERE cci.cst_lastname   != TRIM(cci.cst_lastname)

SELECT * FROM silver.crm_cust_info cci 
WHERE cci.cst_key  != TRIM(cci.cst_key )

SELECT * FROM silver.crm_cust_info cci 
WHERE cci.cst_gndr    != TRIM(cci.cst_gndr )

-- 3) Check data standardization and consistency (compare Silver vs Bronze)
-- Expectation: Standardized values (Male, Female, n/a | Married, Single, n/a)
SELECT DISTINCT cci.cst_gndr  FROM silver.crm_cust_info cci ;
SELECT DISTINCT cci.cst_gndr  FROM bronze.crm_cust_info cci ;

SELECT DISTINCT cci.cst_marital_status FROM silver.crm_cust_info cci;
SELECT DISTINCT cci.cst_marital_status FROM bronze.crm_cust_info cci;

-- 4) Check for invalid or out-of-range dates
-- Expectation: No results (no future dates or dates before 1995-01-01)
SELECT * FROM silver.crm_cust_info cci 
WHERE cci.cst_create_date > GETDATE() OR cci.cst_create_date < '1995-01-01'OR LEN(cci.cst_create_date) != 10



/*
===============================================================================
Script Name   : Data Quality Checks - bronze.crm_prd_info
Description   : Exploratory quality checks before transforming and loading 
                product data into the Silver layer.
                - Checks for duplicate or NULL primary keys (prd_id).
                - Checks for unwanted leading/trailing spaces in string columns.
                - Checks for negative or NULL values in prd_cost.
                - Reviews distinct values in prd_line for standardization.
                - Validates date order (prd_end_dt vs prd_start_dt).
===============================================================================
*/

-- 1) Check for duplicates or NULLs in Primary Key (prd_id)
-- Expectation: No results
SELECT 
	cpi.prd_id,
	count(*) dp_check
FROM silver.crm_prd_info cpi 
GROUP BY cpi.prd_id
HAVING count(*) > 1 OR cpi.prd_id IS NULL
-- No action needed; no duplicates found here

-- 2) Check for unwanted leading/trailing spaces in string columns
-- Expectation: No results
SELECT * from silver.crm_prd_info cpi 
WHERE cpi.prd_key != TRIM(cpi.prd_key)

SELECT * from silver.crm_prd_info cpi 
WHERE cpi.prd_nm != TRIM(cpi.prd_nm)

SELECT * from silver.crm_prd_info cpi 
WHERE cpi.prd_line  != TRIM(cpi.prd_line)

-- 3) Check for negative or NULL values in product cost
-- Expectation: No negative or NULL costs (NULLs found and need handling)
SELECT * from silver.crm_prd_info cpi 
WHERE cpi.prd_cost < 0 OR cpi.prd_cost IS NULL

-- 4) Review distinct values in prd_line for standardization
-- Action: Map codes to full descriptive names using CASE WHEN
SELECT DISTINCT prd_line 
FROM silver.crm_prd_info;

-- 5) Check for invalid date ranges (end date earlier than start date)
-- Expectation: No results (issues found; handle using LEAD() - 1 day)
SELECT * 
FROM silver.crm_prd_info
WHERE prd_end_dt < prd_start_dt OR len(prd_end_dt) != 10 OR len(prd_start_dt ) != 10




/*
===============================================================================
Script Name   : Data Quality Checks - bronze.crm_sales_details
Description   : Exploratory quality checks before transforming and loading
                sales transaction data into the Silver layer.
                - Previews sample records.
                - Checks for unwanted leading/trailing spaces in keys.
                - Checks referential integrity against Silver product and customer tables.
                - Validates integer-formatted dates (YYYYMMDD) and date ordering logic.
                - Validates business rules across sales, quantity, and price.
===============================================================================
*/

-- 0) Quick preview of sample rows to inspect raw structure and formats
SELECT TOP 10 * FROM silver.crm_sales_details csd 

-- 1) Check sls_ord_num and sls_prd_key for unwanted leading/trailing spaces
-- Expectation: No results (note: add IS NULL check if testing for NULL keys as well)
SELECT * FROM silver.crm_sales_details csd 
WHERE csd.sls_ord_num != TRIM(csd.sls_ord_num)

SELECT * FROM silver.crm_sales_details csd 
WHERE csd.sls_prd_key != TRIM(csd.sls_prd_key )


-- 2) Check referential integrity for sls_prd_key against silver.crm_prd_info
-- Expectation: No results
SELECT * FROM silver.crm_sales_details csd 
WHERE csd.sls_prd_key NOT IN (SELECT cpi.prd_key FROM silver.crm_prd_info cpi )

-- 3) Check referential integrity for sls_cust_id against silver.crm_cust_info
-- Expectation: No results
SELECT * FROM silver.crm_sales_details csd 
WHERE csd.sls_cust_id NOT IN (SELECT cci.cst_id FROM silver.crm_cust_info cci )

-- 4) Check integer-formatted dates (YYYYMMDD) for invalid values in sls_order_dt
-- Expectation: No results (found 0s and malformed values: 32154, 5489 in source CSV)
SELECT *
FROM DataWarehouse.silver.crm_sales_details csd
WHERE csd.sls_order_dt <= 0 OR csd.sls_order_dt IS NULL 
OR csd.sls_order_dt > 20500101 
OR csd.sls_order_dt < 19500101
OR LEN(csd.sls_order_dt) != 8 

-- 5) Check date order logic (order date <= ship date <= due date)
-- Expectation: No results
SELECT
    sls_ord_num,
    sls_prd_key,
    sls_cust_id,
    sls_order_dt,
    sls_ship_dt,
    sls_due_dt,
    sls_sales,
    sls_quantity,
    sls_price
FROM DataWarehouse.silver.crm_sales_details
WHERE sls_order_dt > sls_ship_dt
   OR sls_ship_dt > sls_due_dt;

-- 6) Check data consistency between Sales, Quantity, and Price and preview fixes
-- Rule: Sales = Quantity * Price; values must not be NULL, zero, or negative
SELECT 
	csd.sls_sales ,
	csd.sls_quantity ,
	csd.sls_price ,
	CASE 
		WHEN sls_sales IS NULL OR sls_sales <= 0 OR sls_sales != csd.sls_quantity * ABS(csd.sls_price)
		THEN csd.sls_quantity * ABS(csd.sls_price)
		ELSE csd.sls_sales 
	END sls_sales,
	CASE
		WHEN csd.sls_price IS NULL OR csd.sls_price <=0 or csd.sls_price != csd.sls_sales / NULLIF(csd.sls_quantity , 0)
		THEN csd.sls_sales / NULLIF(csd.sls_quantity , 0)
		ELSE csd.sls_price 
	END sls_price
FROM silver.crm_sales_details csd 
WHERE csd.sls_sales != csd.sls_quantity * csd.sls_price
OR csd.sls_sales IS NULL OR csd.sls_quantity IS NULL OR csd.sls_price IS NULL
OR csd.sls_sales <= 0 OR csd.sls_quantity <= 0 OR csd.sls_price <= 0




-- ERP 

/*
===============================================================================
Script Name   : Data Quality Checks - bronze.erp_cust_az12
Description   : Exploratory quality checks before transforming and loading
                ERP customer data into the Silver layer.
                - Checks key compatibility (cid) with CRM customer keys (cst_key).
                - Identifies unrealistic birthdates (before 1930 or future dates).
                - Reviews distinct gender values and previews standardized output.
                - Verifies final loaded records in silver.erp_cust_az12.
===============================================================================
*/

-- 1) Data Integrity: Inspect raw cid format against CRM cst_key
SELECT cid FROM silver.erp_cust_az12 eca; 
SELECT cci.cst_key FROM silver.crm_cust_info cci;

-- Find cid values that do not start with 'AW' (e.g., prefixed with 'NAS')
SELECT 
	eca.cid
FROM silver.erp_cust_az12 eca 
WHERE eca.cid NOT LIKE 'AW%'

-- Preview cid cleanup after stripping the 3-character prefix
-- (Note: missing '%' wildcard in WHERE clause: 'AW' should be 'AW%', and alias 'cia' -> 'cid')
SELECT 
	CASE 
		WHEN eca.cid NOT LIKE 'AW%' THEN SUBSTRING(eca.cid,4,len(eca.cid))
		ELSE eca.cid
	END cia
FROM silver.erp_cust_az12 eca 
WHERE eca.cid NOT LIKE 'AW%'


-- 2) Check Birthdates (bdate): Identify out-of-range dates (too old or in the future)
-- Expectation: Invalid dates are replaced with NULL
SELECT 
	CASE 
		WHEN eca.bdate < '1930-01-01' OR eca.bdate > GETDATE() THEN NULL 
		ELSE eca.bdate 
	END bdate
FROM silver.erp_cust_az12 eca 
WHERE eca.bdate < '1930-01-01' OR eca.bdate > GETDATE()


-- 3) Check Data Consistency: Preview standardized gender (gen) values
-- Expectation: Only 'Male', 'Female', or 'n/a'
SELECT DISTINCT 
	CASE 
		WHEN UPPER(TRIM(eca.gen)) IN ('MALE','M') THEN 'Male'
		WHEN UPPER(TRIM(eca.gen)) IN ('FEMALE','F') THEN 'Female'
		ELSE 'n/a'
	END gen
FROM silver.erp_cust_az12 eca 

-- 4) Final check: Review cleaned data in Silver layer
SELECT * FROM silver.erp_cust_az12 eca




/*
===============================================================================
Script Name   : Data Quality Checks & Load - silver.erp_loc_a101
Source Table  : bronze.erp_loc_a101
Target Table  : silver.erp_loc_a101
Description   : Validates ERP location records, verifies referential integrity
                against CRM customers, checks for hidden line-ending characters,
                and reloads standardized data into the Silver layer.
===============================================================================
*/

-- 1) Check for duplicate customer IDs (cid)
-- Expectation: No rows returned
SELECT 
    ela.cid,
    COUNT(*) AS check_dp
FROM silver.erp_loc_a101 ela
GROUP BY ela.cid
HAVING COUNT(*) > 1;

-- 2) Check for unwanted leading/trailing spaces in cid and cntry
-- Expectation: No rows returned
SELECT 
    ela.cid,
    ela.cntry 
FROM silver.erp_loc_a101 ela
WHERE ela.cid != TRIM(ela.cid);

SELECT 
    ela.cntry 
FROM silver.erp_loc_a101 ela
WHERE ela.cntry != TRIM(ela.cntry);

-- 3) Referential Integrity: Verify cid matches silver.crm_cust_info.cst_key
-- Expectation: No rows returned (run against bronze.erp_loc_a101 before load)
SELECT 
    REPLACE(ela.cid, '-', '') AS cid,
    ela.cntry 
FROM silver.erp_loc_a101 ela
WHERE REPLACE(ela.cid, '-', '') NOT IN (
    SELECT cci.cst_key FROM silver.crm_cust_info cci
);

-- 4) Data Standardization & Consistency: Inspect distinct country values
SELECT DISTINCT
    ela.cntry 
FROM silver.erp_loc_a101 ela;

-- 5) Hidden Characters Check: Detect trailing control chars (e.g., CHAR(13) / CR)
SELECT DISTINCT 
    ela.cntry,
    LEN(ela.cntry) AS raw_len,
    LEN(TRIM(ela.cntry)) AS trimmed_len,
    ASCII(RIGHT(ela.cntry, 1)) AS last_char_code
FROM silver.erp_loc_a101 ela;



/*
===============================================================================
Script Name   : Data Quality Checks - silver.erp_px_cat_g1v2
Target Table  : silver.erp_px_cat_g1v2
Description   : Post-load data quality checks for ERP product category data
                in the Silver layer.
                - Verifies referential integrity of category id against silver.crm_prd_info.cat_id.
                - Checks cat, subcat, and maintenance for unwanted leading/trailing spaces.
                - Confirms distinct values of maintenance are clean and consistent.
===============================================================================
*/

-- 1) Referential Integrity: Verify all category IDs exist in silver.crm_prd_info
-- Expectation: No rows returned (or review unmatched categories if expected)
SELECT
    id,
    cat,
    subcat,
    maintenance
FROM silver.erp_px_cat_g1v2
WHERE id NOT IN (SELECT cpi.cat_id FROM silver.crm_prd_info cpi);

-- 2) Check for unwanted leading/trailing spaces in text columns
-- Expectation: No rows returned
SELECT 
    id,
    cat,
    subcat,
    maintenance
FROM silver.erp_px_cat_g1v2 
WHERE cat != TRIM(cat);

SELECT 
    id,
    cat,
    subcat,
    maintenance
FROM silver.erp_px_cat_g1v2 
WHERE subcat != TRIM(subcat);

SELECT 
    id,
    cat,
    subcat,
    maintenance
FROM silver.erp_px_cat_g1v2 
WHERE maintenance != TRIM(maintenance);

-- 3) Data Standardization & Consistency: Verify distinct values in maintenance
-- Expectation: Clean, consistent values (e.g., 'Yes', 'No') with no hidden characters
SELECT DISTINCT 
    epcgv.maintenance
FROM silver.erp_px_cat_g1v2 epcgv;