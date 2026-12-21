# Library Management System

## 1. Project Overview

The **Library Management System** is a database project developed using MySQL. Its purpose is to manage the main operations of a library, including book management, member registration, borrowing and returning books, reservations, and fine assessment.

The system uses a relational database structure to organise information efficiently, maintain data consistency, and support common library transactions.

## 2. Technologies Used

- **Database Management System:** MySQL
- **Database Tool:** MySQL Workbench
- **Query Language:** SQL
- **Character Encoding:** UTF-8 (utf8mb4)

## 3. Database Structure

The database is named `library_course_project` and contains the following main tables:

| Table | Description |
|---|---|
| `books` | Stores book information. |
| `authors` | Stores author details. |
| `book_authors` | Establishes relationships between books and authors. |
| `categories` | Organises books into categories. |
| `copies` | Stores individual physical copies of books. |
| `members` | Stores library member information. |
| `staff` | Stores library staff information. |
| `loans` | Records borrowing and returning transactions. |
| `reservations` | Manages book reservations. |
| `fines` | Records fines associated with loans. |

## 4. Main Features

The system implements several important library management operations:

- Book, author, category, member and staff record management.
- Tracking the availability and status of book copies.
- Borrowing books and recording loan information.
- Returning books and assessing fines when applicable.
- Renewing active loans and updating due dates.
- Managing book reservations.
- Monitoring active, returned and overdue loans.
- Retrieving library information through SQL queries and database views.

## 5. Database Development and Implementation

The database was designed using relational database principles. Primary keys and foreign keys establish relationships between tables, while integrity constraints help maintain data accuracy and consistency.

The project also incorporates stored procedures for core transactions, including borrowing a copy, returning a copy and renewing a loan.

Views are used to simplify frequently required queries, including book availability and member loan summaries.

## 6. Performance Analysis

Database performance was examined using MySQL's `EXPLAIN ANALYZE` statement.

Indexes were created to support frequently executed queries, including loan searches, book availability checks and full-text title searches.

The analysis considers execution plans, estimated costs, actual execution times and row retrieval to evaluate how effectively the database handles different workloads.

## 7. How to Run the Project

1. Install MySQL Server and MySQL Workbench.
2. Clone or download this repository.
3. Open MySQL Workbench and connect to your local MySQL Server.
4. Open the file `library_management_system_script.sql`.
5. Execute the SQL script to create and populate the database and implement its main features.
6. Refresh the Schemas panel and select `library_course_project`.
7. Run the relevant queries and procedures to explore the system.

**Note:** MySQL 8.0 or a compatible newer version is recommended because the project uses MySQL 8 features, including the `utf8mb4_0900_ai_ci` collation and `EXPLAIN ANALYZE`.

## 8. Project Files

- `library_management_system_script.sql` – Main SQL implementation containing database creation, tables, sample records, queries, procedures, views and performance-related operations.
- `Library_Management_System_Report` – Academic report documenting the database design, implementation and performance analysis.

## 9. Conclusion

This project demonstrates the design and implementation of a relational database for a Library Management System. It applies SQL concepts such as relational modelling, constraints, joins, stored procedures, views, indexing and performance analysis to a practical application.

The system provides a structured foundation for managing library operations while demonstrating the importance of database integrity, efficient data retrieval and reliable transaction processing.

---

**Project:** Library Management System  
**Database:** MySQL  
**Project Type:** Database Course Project
