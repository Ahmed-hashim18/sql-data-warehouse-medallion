# SQL Server Data Warehouse — Medallion Architecture

> **Note:** This is my **first foundational Data Engineering project**, built for learning and hands-on practice as part of my career transition into Data Engineering. Originally guided by *Data with Baraa*, I independently recreated the architecture diagrams, documented the layers, and wrote/refactored the SQL scripts to master ETL concepts, data quality checks, and dimensional modeling.

---

## 📌 Project Overview

This repository implements an end-to-end **SQL Server Data Warehouse** using the **Medallion Architecture** (`Bronze` → `Silver` → `Gold`). The goal is to transform raw CSV source files into clean, standardized, and business-ready analytical models.

---

## 🏗️ Data Architecture

### 1. Architecture Layers (End-to-End Flow)
Raw CSV files are ingested into the warehouse in batch mode, cleansed and standardized in the Silver layer, and exposed as business-ready views in the Gold layer for analytics and reporting.

![Data Architecture Layers](docs/architecture_layers.png)

### 2. Layer Scope & Responsibilities
Below is the breakdown of each layer's definition, objective, object type, load method, transformation scope, data modeling approach, and target audience:

![Data Architecture Scope](docs/architecture_scope.png)

| Layer | Definition | Objective | Object Type | Load Method | Data Transformation | Data Modeling | Target Audience |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| **Bronze** | Raw, unprocessed data as-is from sources | Traceability & debugging | Tables | Full Load (`TRUNCATE & INSERT`) | None (as-is) | None (as-is) | Data Engineers |
| **Silver** | Clean & standardized data | Intermediate layer to prepare data for analysts | Tables | Full Load (`TRUNCATE & INSERT`) | Data cleaning, standardization, normalization, derived columns, enrichment | None (as-is) | Data Engineers, Data Analysts |
| **Gold** | Business-ready data | Provide data for reporting & analytics | Views | None (virtual) | Data integration, aggregation, business logic & rules | Star Schema, Aggregated Objects, Flat Tables | Data Analysts, Business Users |

---

## 📂 Repository Structure

```text
sql-data-warehouse-medallion/
├── datasets/       # Raw CSV source files (CRM & ERP)
├── docs/
│   ├── architecture_layers.png
│   ├── architecture_scope.png
│   └── naming_conventions.md   # Naming standards & rules
├── scripts/
│   ├── bronze/     # DDL & bulk load procedures for raw data
│   ├── silver/     # DDL, data cleaning & standardization scripts
│   └── gold/       # Business-ready analytical views (Star Schema)
└── README.md
```

---

## 🛠️ Tech Stack
* **Database:** Microsoft SQL Server (Docker)
* **Client:** DBeaver
* **Design & Documentation:** draw.io, Markdown
* **Version Control:** Git & GitHub

---

## 🎯 Career Transition Roadmap
After completing this foundational Data Warehouse project, the next step is a guided SQL analytics / exploratory data analysis (EDA) project from the course track , followed by **independent portfolio projects** using real-world public datasets (e.g., government open data), Python, and PySpark to tackle larger-scale data quality and pipeline engineering problems.


