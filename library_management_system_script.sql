-- Database Fundamentals & Systems Course Project
-- MySQL 8.0 Library Management System (two-student project)
-- All sample people and contact details in this file are fictional teaching data.
-- Import command: mysql -u root -p < library_management_system.sql

SET NAMES utf8mb4;
CREATE DATABASE IF NOT EXISTS library_course_project
  DEFAULT CHARACTER SET utf8mb4
  COLLATE utf8mb4_0900_ai_ci;
USE library_course_project;

SET FOREIGN_KEY_CHECKS = 0;
DROP TABLE IF EXISTS fines;
DROP TABLE IF EXISTS reservations;
DROP TABLE IF EXISTS loans;
DROP TABLE IF EXISTS book_authors;
DROP TABLE IF EXISTS copies;
DROP TABLE IF EXISTS books;
DROP TABLE IF EXISTS authors;
DROP TABLE IF EXISTS categories;
DROP TABLE IF EXISTS members;
DROP TABLE IF EXISTS staff;
SET FOREIGN_KEY_CHECKS = 1;

-- 1. Core reference tables
CREATE TABLE members (
  member_id INT AUTO_INCREMENT PRIMARY KEY,
  member_number VARCHAR(20) NOT NULL UNIQUE,
  full_name VARCHAR(100) NOT NULL,
  email VARCHAR(120) NOT NULL UNIQUE,
  phone VARCHAR(30),
  member_type ENUM('undergraduate', 'postgraduate', 'staff', 'external')
    NOT NULL DEFAULT 'undergraduate',
  membership_status ENUM('active', 'suspended', 'expired')
    NOT NULL DEFAULT 'active',
  registered_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
) ENGINE = InnoDB;

CREATE TABLE staff (
  staff_id INT AUTO_INCREMENT PRIMARY KEY,
  staff_number VARCHAR(20) NOT NULL UNIQUE,
  full_name VARCHAR(100) NOT NULL,
  email VARCHAR(120) NOT NULL UNIQUE,
  staff_role ENUM('librarian', 'administrator') NOT NULL DEFAULT 'librarian',
  is_active BOOLEAN NOT NULL DEFAULT TRUE
) ENGINE = InnoDB;

CREATE TABLE categories (
  category_id INT AUTO_INCREMENT PRIMARY KEY,
  category_name VARCHAR(80) NOT NULL UNIQUE,
  category_description VARCHAR(255)
) ENGINE = InnoDB;

CREATE TABLE authors (
  author_id INT AUTO_INCREMENT PRIMARY KEY,
  author_name VARCHAR(120) NOT NULL,
  INDEX idx_authors_name (author_name)
) ENGINE = InnoDB;

CREATE TABLE books (
  book_id INT AUTO_INCREMENT PRIMARY KEY,
  isbn VARCHAR(20) NOT NULL UNIQUE,
  title VARCHAR(255) NOT NULL,
  category_id INT NOT NULL,
  publisher VARCHAR(120),
  publication_year SMALLINT,
  language VARCHAR(40) NOT NULL DEFAULT 'English',
  book_description TEXT,
  CONSTRAINT fk_books_category
    FOREIGN KEY (category_id) REFERENCES categories(category_id)
    ON UPDATE CASCADE ON DELETE RESTRICT,
  CONSTRAINT chk_books_year
    CHECK (publication_year IS NULL OR publication_year BETWEEN 1000 AND 2100),
  INDEX idx_books_category_title (category_id, title),
  FULLTEXT INDEX ft_books_title (title)
) ENGINE = InnoDB;

-- A book can have several authors, and an author can write several books.
CREATE TABLE book_authors (
  book_id INT NOT NULL,
  author_id INT NOT NULL,
  author_order TINYINT UNSIGNED NOT NULL DEFAULT 1,
  PRIMARY KEY (book_id, author_id),
  CONSTRAINT fk_book_authors_book
    FOREIGN KEY (book_id) REFERENCES books(book_id)
    ON UPDATE CASCADE ON DELETE CASCADE,
  CONSTRAINT fk_book_authors_author
    FOREIGN KEY (author_id) REFERENCES authors(author_id)
    ON UPDATE CASCADE ON DELETE RESTRICT,
  INDEX idx_book_authors_author (author_id, book_id)
) ENGINE = InnoDB;


CREATE TABLE copies (
  copy_id INT AUTO_INCREMENT PRIMARY KEY,
  book_id INT NOT NULL,
  barcode VARCHAR(40) NOT NULL UNIQUE,
  shelf_location VARCHAR(60) NOT NULL,
  copy_status ENUM('available', 'on_loan', 'reserved', 'lost', 'damaged')
    NOT NULL DEFAULT 'available',
  acquisition_date DATE NOT NULL,
  CONSTRAINT fk_copies_book
    FOREIGN KEY (book_id) REFERENCES books(book_id)
    ON UPDATE CASCADE ON DELETE RESTRICT,
  INDEX idx_copies_book_status (book_id, copy_status),
  INDEX idx_copies_status (copy_status)
) ENGINE = InnoDB;

-- 2. Transaction tables
CREATE TABLE loans (
  loan_id INT AUTO_INCREMENT PRIMARY KEY,
  copy_id INT NOT NULL,
  member_id INT NOT NULL,
  issued_by INT NOT NULL,
  loan_date DATE NOT NULL,
  due_date DATE NOT NULL,
  return_date DATE,
  renewal_count TINYINT UNSIGNED NOT NULL DEFAULT 0,
  loan_status ENUM('active', 'returned', 'overdue') NOT NULL DEFAULT 'active',
  CONSTRAINT fk_loans_copy
    FOREIGN KEY (copy_id) REFERENCES copies(copy_id)
    ON UPDATE CASCADE ON DELETE RESTRICT,
  CONSTRAINT fk_loans_member
    FOREIGN KEY (member_id) REFERENCES members(member_id)
    ON UPDATE CASCADE ON DELETE RESTRICT,
  CONSTRAINT fk_loans_staff
    FOREIGN KEY (issued_by) REFERENCES staff(staff_id)
    ON UPDATE CASCADE ON DELETE RESTRICT,
  CONSTRAINT chk_loans_due_date CHECK (due_date >= loan_date),
  CONSTRAINT chk_loans_return_date
    CHECK (return_date IS NULL OR return_date >= loan_date),
  CONSTRAINT chk_loans_renewals CHECK (renewal_count <= 3),
  INDEX idx_loans_member_status_due (member_id, loan_status, due_date),
  INDEX idx_loans_status_due (loan_status, due_date),
  INDEX idx_loans_copy_date (copy_id, loan_date)
) ENGINE = InnoDB;

CREATE TABLE reservations (
  reservation_id INT AUTO_INCREMENT PRIMARY KEY,
  book_id INT NOT NULL,
  member_id INT NOT NULL,
  reserved_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  expiry_date DATE NOT NULL,
  reservation_status ENUM('waiting', 'fulfilled', 'cancelled', 'expired')
    NOT NULL DEFAULT 'waiting',
  CONSTRAINT fk_reservations_book
    FOREIGN KEY (book_id) REFERENCES books(book_id)
    ON UPDATE CASCADE ON DELETE RESTRICT,
  CONSTRAINT fk_reservations_member
    FOREIGN KEY (member_id) REFERENCES members(member_id)
    ON UPDATE CASCADE ON DELETE RESTRICT,
  INDEX idx_reservations_book_queue (book_id, reservation_status, reserved_at),
  INDEX idx_reservations_member_status (member_id, reservation_status)
) ENGINE = InnoDB;

CREATE TABLE fines (
  fine_id INT AUTO_INCREMENT PRIMARY KEY,
  loan_id INT NOT NULL UNIQUE,
  amount DECIMAL(8,2) NOT NULL,
  reason VARCHAR(255) NOT NULL,
  assessed_at DATE NOT NULL,
  paid_at DATE,
  fine_status ENUM('unpaid', 'paid', 'waived') NOT NULL DEFAULT 'unpaid',
  CONSTRAINT fk_fines_loan
    FOREIGN KEY (loan_id) REFERENCES loans(loan_id)
    ON UPDATE CASCADE ON DELETE RESTRICT,
  CONSTRAINT chk_fines_amount CHECK (amount >= 0),
  CONSTRAINT chk_fines_paid_date
    CHECK (paid_at IS NULL OR paid_at >= assessed_at),
  INDEX idx_fines_status_date (fine_status, assessed_at)
) ENGINE = InnoDB;

-- 3. Transactional stored procedures
DELIMITER ;

DROP PROCEDURE IF EXISTS borrow_copy;
DROP PROCEDURE IF EXISTS return_copy;
DROP PROCEDURE IF EXISTS renew_loan;

DELIMITER //

CREATE PROCEDURE borrow_copy(
  IN p_copy_id INT,
  IN p_member_id INT,
  IN p_staff_id INT,
  IN p_days INT
)
BEGIN
  DECLARE v_copy_status VARCHAR(20) DEFAULT NULL;
  DECLARE v_member_status VARCHAR(20) DEFAULT NULL;
  DECLARE v_active_loans INT DEFAULT 0;

  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN
    ROLLBACK;
    RESIGNAL;
  END;

  IF p_days IS NULL OR p_days < 1 OR p_days > 60 THEN
    SIGNAL SQLSTATE '45000'
      SET MESSAGE_TEXT = 'Loan period must be between 1 and 60 days.';
  END IF;

  START TRANSACTION;

  -- Locking the copy prevents two borrowers from taking the same item.
  SELECT copy_status INTO v_copy_status
  FROM copies
  WHERE copy_id = p_copy_id
  FOR UPDATE;

  IF v_copy_status IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'The selected copy does not exist.';
  ELSEIF v_copy_status <> 'available' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'The selected copy is not available.';
  END IF;

  -- The member lock makes the five-active-loan check reliable.
  SELECT membership_status INTO v_member_status
  FROM members
  WHERE member_id = p_member_id
  FOR UPDATE;

  IF v_member_status IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'The selected member does not exist.';
  ELSEIF v_member_status <> 'active' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'The membership is not active.';
  END IF;

  IF NOT EXISTS (SELECT 1 FROM staff WHERE staff_id = p_staff_id AND is_active = TRUE) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'The issuing staff account is not active.';
  END IF;

  SELECT COUNT(*) INTO v_active_loans
  FROM loans
  WHERE member_id = p_member_id
    AND loan_status IN ('active', 'overdue');

  IF v_active_loans >= 5 THEN
    SIGNAL SQLSTATE '45000'
      SET MESSAGE_TEXT = 'The member has reached the five-loan limit.';
  END IF;

  INSERT INTO loans (
    copy_id, member_id, issued_by, loan_date, due_date, loan_status
  ) VALUES (
    p_copy_id, p_member_id, p_staff_id, CURDATE(),
    DATE_ADD(CURDATE(), INTERVAL p_days DAY), 'active'
  );

  UPDATE copies
  SET copy_status = 'on_loan'
  WHERE copy_id = p_copy_id;

  COMMIT;
END//

CREATE PROCEDURE return_copy(IN p_loan_id INT)
BEGIN
  DECLARE v_copy_id INT DEFAULT NULL;
  DECLARE v_due_date DATE DEFAULT NULL;
  DECLARE v_loan_status VARCHAR(20) DEFAULT NULL;

  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN
    ROLLBACK;
    RESIGNAL;
  END;

  START TRANSACTION;

  SELECT copy_id, due_date, loan_status
  INTO v_copy_id, v_due_date, v_loan_status
  FROM loans
  WHERE loan_id = p_loan_id
  FOR UPDATE;

  IF v_copy_id IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'The selected loan does not exist.';
  ELSEIF v_loan_status = 'returned' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'This loan has already been returned.';
  END IF;

  UPDATE loans
  SET return_date = CURDATE(), loan_status = 'returned'
  WHERE loan_id = p_loan_id;

  UPDATE copies
  SET copy_status = 'available'
  WHERE copy_id = v_copy_id;

  -- Demonstration rule: 0.50 per late day, capped at 50.00 per loan.
  IF CURDATE() > v_due_date THEN
    INSERT INTO fines (
      loan_id, amount, reason, assessed_at, fine_status
    ) VALUES (
      p_loan_id,
      LEAST(DATEDIFF(CURDATE(), v_due_date) * 0.50, 50.00),
      'Late return',
      CURDATE(),
      'unpaid'
    )
    ON DUPLICATE KEY UPDATE
      amount = VALUES(amount),
      reason = VALUES(reason);
  END IF;

  COMMIT;
END//

CREATE PROCEDURE renew_loan(
  IN p_loan_id INT,
  IN p_extra_days INT
)
BEGIN
  DECLARE v_copy_id INT DEFAULT NULL;
  DECLARE v_book_id INT DEFAULT NULL;
  DECLARE v_due_date DATE DEFAULT NULL;
  DECLARE v_renewal_count TINYINT UNSIGNED DEFAULT 0;
  DECLARE v_loan_status VARCHAR(20) DEFAULT NULL;
  DECLARE v_waiting_holds INT DEFAULT 0;

  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN
    ROLLBACK;
    RESIGNAL;
  END;

  IF p_extra_days IS NULL OR p_extra_days < 1 OR p_extra_days > 30 THEN
    SIGNAL SQLSTATE '45000'
      SET MESSAGE_TEXT = 'Renewal extension must be between 1 and 30 days.';
  END IF;

  START TRANSACTION;

  SELECT l.copy_id, cp.book_id, l.due_date, l.renewal_count, l.loan_status
  INTO v_copy_id, v_book_id, v_due_date, v_renewal_count, v_loan_status
  FROM loans AS l
  JOIN copies AS cp ON cp.copy_id = l.copy_id
  WHERE l.loan_id = p_loan_id
  FOR UPDATE;

  IF v_copy_id IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'The selected loan does not exist.';
  ELSEIF v_loan_status <> 'active' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Only active loans can be renewed.';
  ELSEIF v_renewal_count >= 3 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Maximum renewal limit (3) has been reached.';
  ELSEIF CURDATE() > v_due_date THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Overdue loans cannot be renewed before return.';
  END IF;

  SELECT COUNT(*) INTO v_waiting_holds
  FROM reservations
  WHERE book_id = v_book_id
    AND reservation_status = 'waiting'
    AND expiry_date >= CURDATE();

  IF v_waiting_holds > 0 THEN
    SIGNAL SQLSTATE '45000'
      SET MESSAGE_TEXT = 'Cannot renew: another member has an active reservation for this title.';
  END IF;

  UPDATE loans
  SET due_date = DATE_ADD(due_date, INTERVAL p_extra_days DAY),
      renewal_count = renewal_count + 1
  WHERE loan_id = p_loan_id;

  COMMIT;
END//

DELIMITER ;

-- 4. Fictional sample data for demonstrating the schema
INSERT INTO members (
  member_id, member_number, full_name, email, phone, member_type, membership_status
) VALUES
  (1, 'DEMO-M001', 'Alex Morgan', 'alex.morgan@example.invalid', NULL, 'undergraduate', 'active'),
  (2, 'DEMO-M002', 'Sam Lee', 'sam.lee@example.invalid', NULL, 'undergraduate', 'active'),
  (3, 'DEMO-M003', 'Jordan Wu', 'jordan.wu@example.invalid', NULL, 'postgraduate', 'active'),
  (4, 'DEMO-M004', 'Taylor Chen', 'taylor.chen@example.invalid', NULL, 'undergraduate', 'active'),
  (5, 'DEMO-M005', 'Casey Zhang', 'casey.zhang@example.invalid', NULL, 'external', 'active'),
  (6, 'DEMO-M006', 'Robin Li', 'robin.li@example.invalid', NULL, 'staff', 'suspended');

INSERT INTO staff (staff_id, staff_number, full_name, email, staff_role) VALUES
  (1, 'DEMO-S001', 'Librarian One', 'librarian.one@example.invalid', 'librarian'),
  (2, 'DEMO-S002', 'Librarian Two', 'librarian.two@example.invalid', 'librarian'),
  (3, 'DEMO-S003', 'System Administrator', 'admin@example.invalid', 'administrator');

INSERT INTO categories (category_id, category_name, category_description) VALUES
  (1, 'Database Systems', 'Database theory, design, implementation, and administration'),
  (2, 'Software Engineering', 'Software design, programming, and maintenance'),
  (3, 'Algorithms', 'Algorithms, complexity, and problem solving'),
  (4, 'Artificial Intelligence', 'Machine learning, reasoning, and intelligent systems'),
  (5, 'Data Science', 'Data analysis, mining, and visualization');

INSERT INTO authors (author_id, author_name) VALUES
  (1, 'Abraham Silberschatz'),
  (2, 'Henry F. Korth'),
  (3, 'S. Sudarshan'),
  (4, 'Ramez Elmasri'),
  (5, 'Shamkant B. Navathe'),
  (6, 'Robert C. Martin'),
  (7, 'Thomas H. Cormen'),
  (8, 'Charles E. Leiserson'),
  (9, 'Ronald L. Rivest'),
  (10, 'Clifford Stein'),
  (11, 'Andrew Hunt'),
  (12, 'David Thomas'),
  (13, 'Stuart Russell'),
  (14, 'Peter Norvig'),
  (15, 'Jiawei Han'),
  (16, 'Micheline Kamber'),
  (17, 'Jian Pei'),
  (18, 'Peter B. Galvin'),
  (19, 'Greg Gagne');

INSERT INTO books (
  book_id, isbn, title, category_id, publisher, publication_year, book_description
) VALUES
  (1, 'DEMO-ISBN-001', 'Database System Concepts', 1, 'McGraw-Hill', 2020,
   'A textbook covering relational databases, SQL, storage, transactions, and system architecture.'),
  (2, 'DEMO-ISBN-002', 'Fundamentals of Database Systems', 1, 'Pearson', 2016,
   'An introduction to data models, normalization, query processing, and database applications.'),
  (3, 'DEMO-ISBN-003', 'Clean Code', 2, 'Prentice Hall', 2008,
   'A practical book about readable and maintainable software.'),
  (4, 'DEMO-ISBN-004', 'Introduction to Algorithms', 3, 'MIT Press', 2022,
   'A comprehensive introduction to algorithms and data structures.'),
  (5, 'DEMO-ISBN-005', 'The Pragmatic Programmer', 2, 'Addison-Wesley', 2019,
   'Software-development lessons and practical programming advice.'),
  (6, 'DEMO-ISBN-006', 'Artificial Intelligence: A Modern Approach', 4, 'Pearson', 2021,
   'A broad textbook on artificial-intelligence concepts and methods.'),
  (7, 'DEMO-ISBN-007', 'Data Mining: Concepts and Techniques', 5, 'Morgan Kaufmann', 2011,
   'An introduction to data-mining methods and applications.'),
  (8, 'DEMO-ISBN-008', 'Operating System Concepts', 2, 'Wiley', 2018,
   'A textbook on processes, memory, storage, and operating-system design.');

INSERT INTO book_authors (book_id, author_id, author_order) VALUES
  (1, 1, 1), (1, 2, 2), (1, 3, 3),
  (2, 4, 1), (2, 5, 2),
  (3, 6, 1),
  (4, 7, 1), (4, 8, 2), (4, 9, 3), (4, 10, 4),
  (5, 11, 1), (5, 12, 2),
  (6, 13, 1), (6, 14, 2),
  (7, 15, 1), (7, 16, 2), (7, 17, 3),
  (8, 1, 1), (8, 18, 2), (8, 19, 3);

INSERT INTO copies (
  copy_id, book_id, barcode, shelf_location, copy_status, acquisition_date
) VALUES
  (1, 1, 'LIB-000001', 'DB-A01', 'available', '2026-01-10'),
  (2, 1, 'LIB-000002', 'DB-A01', 'on_loan', '2026-01-10'),
  (3, 2, 'LIB-000003', 'DB-A02', 'available', '2026-01-12'),
  (4, 3, 'LIB-000004', 'SE-B01', 'on_loan', '2026-02-01'),
  (5, 4, 'LIB-000005', 'AL-C01', 'available', '2026-02-03'),
  (6, 5, 'LIB-000006', 'SE-B02', 'on_loan', '2026-02-08'),
  (7, 6, 'LIB-000007', 'AI-D01', 'available', '2026-02-15'),
  (8, 7, 'LIB-000008', 'DS-E01', 'on_loan', '2026-02-20'),
  (9, 8, 'LIB-000009', 'OS-F01', 'available', '2026-03-01'),
  (10, 8, 'LIB-000010', 'OS-F01', 'on_loan', '2026-03-01'),
  (11, 3, 'LIB-000011', 'SE-B01', 'lost', '2026-03-05'),
  (12, 4, 'LIB-000012', 'AL-C01', 'damaged', '2026-03-08');

INSERT INTO loans (
  loan_id, copy_id, member_id, issued_by, loan_date, due_date,
  return_date, renewal_count, loan_status
) VALUES
  (1, 1, 1, 1, DATE_SUB(CURDATE(), INTERVAL 40 DAY),
   DATE_SUB(CURDATE(), INTERVAL 26 DAY), DATE_SUB(CURDATE(), INTERVAL 27 DAY), 0, 'returned'),
  (2, 2, 2, 1, DATE_SUB(CURDATE(), INTERVAL 10 DAY),
   DATE_ADD(CURDATE(), INTERVAL 4 DAY), NULL, 0, 'active'),
  (3, 3, 3, 2, DATE_SUB(CURDATE(), INTERVAL 30 DAY),
   DATE_SUB(CURDATE(), INTERVAL 16 DAY), DATE_SUB(CURDATE(), INTERVAL 10 DAY), 1, 'returned'),
  (4, 4, 4, 1, DATE_SUB(CURDATE(), INTERVAL 7 DAY),
   DATE_ADD(CURDATE(), INTERVAL 7 DAY), NULL, 0, 'active'),
  (5, 5, 5, 2, DATE_SUB(CURDATE(), INTERVAL 25 DAY),
   DATE_SUB(CURDATE(), INTERVAL 11 DAY), DATE_SUB(CURDATE(), INTERVAL 5 DAY), 0, 'returned'),
  (6, 6, 1, 1, DATE_SUB(CURDATE(), INTERVAL 20 DAY),
   DATE_SUB(CURDATE(), INTERVAL 6 DAY), NULL, 0, 'overdue'),
  (7, 7, 2, 2, DATE_SUB(CURDATE(), INTERVAL 15 DAY),
   DATE_SUB(CURDATE(), INTERVAL 1 DAY), DATE_SUB(CURDATE(), INTERVAL 1 DAY), 0, 'returned'),
  (8, 8, 6, 1, DATE_SUB(CURDATE(), INTERVAL 5 DAY),
   DATE_ADD(CURDATE(), INTERVAL 9 DAY), NULL, 0, 'active'),
  (9, 10, 3, 2, DATE_SUB(CURDATE(), INTERVAL 2 DAY),
   DATE_ADD(CURDATE(), INTERVAL 12 DAY), NULL, 0, 'active');

INSERT INTO reservations (
  reservation_id, book_id, member_id, reserved_at, expiry_date, reservation_status
) VALUES
  (1, 1, 4, DATE_SUB(CURRENT_TIMESTAMP, INTERVAL 2 DAY),
   DATE_ADD(CURDATE(), INTERVAL 5 DAY), 'waiting'),
  (2, 6, 1, DATE_SUB(CURRENT_TIMESTAMP, INTERVAL 1 DAY),
   DATE_ADD(CURDATE(), INTERVAL 6 DAY), 'waiting'),
  (3, 3, 5, DATE_SUB(CURRENT_TIMESTAMP, INTERVAL 10 DAY),
   DATE_SUB(CURDATE(), INTERVAL 2 DAY), 'fulfilled');

INSERT INTO fines (
  fine_id, loan_id, amount, reason, assessed_at, paid_at, fine_status
) VALUES
  (1, 3, 3.00, 'Late return', DATE_SUB(CURDATE(), INTERVAL 10 DAY),
   DATE_SUB(CURDATE(), INTERVAL 4 DAY), 'paid'),
  (2, 5, 3.00, 'Late return', DATE_SUB(CURDATE(), INTERVAL 5 DAY), NULL, 'unpaid'),
  (3, 6, 3.00, 'Overdue loan assessment', DATE_SUB(CURDATE(), INTERVAL 1 DAY), NULL, 'unpaid');

-- 5. Useful views
CREATE OR REPLACE VIEW available_book_copies AS
SELECT
  b.book_id,
  b.isbn,
  b.title,
  c.category_name,
  COUNT(cp.copy_id) AS available_copies
FROM books AS b
JOIN categories AS c ON c.category_id = b.category_id
LEFT JOIN copies AS cp
  ON cp.book_id = b.book_id AND cp.copy_status = 'available'
GROUP BY b.book_id, b.isbn, b.title, c.category_name;

CREATE OR REPLACE VIEW member_loan_summary AS
SELECT
  m.member_id,
  m.member_number,
  m.full_name,
  COUNT(CASE WHEN l.loan_status IN ('active', 'overdue') THEN 1 END) AS active_loans,
  COUNT(CASE WHEN l.loan_status = 'overdue' THEN 1 END) AS overdue_loans,
  COALESCE(SUM(CASE WHEN f.fine_status = 'unpaid' THEN f.amount ELSE 0 END), 0) AS unpaid_fines
FROM members AS m
LEFT JOIN loans AS l ON l.member_id = m.member_id
LEFT JOIN fines AS f ON f.loan_id = l.loan_id
GROUP BY m.member_id, m.member_number, m.full_name;

-- 6. Demonstration queries
-- Current loans with book and member details:
SELECT
  l.loan_id,
  m.member_number,
  m.full_name,
  b.title,
  cp.barcode,
  l.loan_date,
  l.due_date,
  l.loan_status
FROM loans AS l
JOIN members AS m ON m.member_id = l.member_id
JOIN copies AS cp ON cp.copy_id = l.copy_id
JOIN books AS b ON b.book_id = cp.book_id
WHERE l.loan_status IN ('active', 'overdue')
ORDER BY l.due_date;

-- Books that currently have no available copy:
SELECT book_id, title, available_copies
FROM available_book_copies
WHERE available_copies = 0;

-- Tests
SELECT copy_id, barcode, copy_status
FROM copies
ORDER BY copy_id;

SELECT member_id, full_name, membership_status
FROM members
WHERE membership_status = 'active';

SELECT staff_id, full_name, is_active
FROM staff
WHERE is_active = TRUE;

CALL borrow_copy(1, 2, 1, 14);

SELECT loan_id, copy_id, member_id, loan_date,
       due_date, loan_status
FROM loans
WHERE copy_id = 1
ORDER BY loan_id DESC;

SELECT copy_id, barcode, copy_status
FROM copies
WHERE copy_id = 1;

-- Test 4.5.2
SELECT loan_id, copy_id, member_id, loan_date,
       due_date, return_date, loan_status
FROM loans
ORDER BY loan_id;

CALL return_copy(2);

SELECT loan_id, copy_id, return_date, loan_status
FROM loans
WHERE loan_id = 2;

SELECT *
FROM fines
WHERE loan_id = 2;

-- Test 4.5.3
SELECT loan_id, member_id, due_date,
       loan_status, renewal_count
FROM loans
WHERE loan_status = 'active';

CALL renew_loan(4, 7);

SELECT loan_id, due_date, renewal_count, loan_status
FROM loans
WHERE loan_id = 4;

-- Section 5 Test
EXPLAIN ANALYZE
SELECT loan_id, copy_id, loan_date, due_date, loan_status
FROM loans
WHERE member_id = 1
  AND loan_status IN ('active', 'overdue')
ORDER BY due_date;

EXPLAIN ANALYZE
SELECT loan_id, member_id, due_date
FROM loans
WHERE loan_status = 'active'
  AND due_date BETWEEN CURDATE()
  AND DATE_ADD(CURDATE(), INTERVAL 7 DAY)
ORDER BY due_date;

EXPLAIN ANALYZE
SELECT copy_id, barcode, shelf_location
FROM copies
WHERE book_id = 1
  AND copy_status = 'available';

EXPLAIN ANALYZE
SELECT book_id, title
FROM books
WHERE MATCH(title)
AGAINST ('database' IN NATURAL LANGUAGE MODE);