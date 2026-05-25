# 🗳️ Online Voting System — MySQL Database Project

A fully database-driven voting system built entirely with **MySQL stored procedures, views, and transactions**. The system manages voter registration, authentication, vote casting, result tabulation, and audit logging — all at the database layer.

---

## 📋 Table of Contents

- [Overview](#overview)
- [Features](#features)
- [Database Schema](#database-schema)
  - [Tables](#tables)
  - [Views](#views)
- [Stored Procedures](#stored-procedures)
- [Setup & Installation](#setup--installation)
- [Usage Examples](#usage-examples)
- [Sample Data](#sample-data)
- [Security Considerations](#security-considerations)
- [Tech Stack](#tech-stack)

---

## Overview

This project implements an **online voting system** where:

- **Voters** (role = 0) can register, log in, and cast a single vote for a group/party.
- **Groups / Parties** (role = 1) are candidates that receive votes from voters.
- All business logic — validation, authentication, voting rules, and result computation — is encapsulated in **stored procedures**, making the database the single source of truth.

---

## Features

| Feature | Description |
|---|---|
| **Role-Based Access** | Two roles — Voter (`0`) and Group/Party (`1`) — stored in a unified `users` table |
| **SHA-256 Password Hashing** | Passwords are hashed using `SHA2(password, 256)` at the database level |
| **One Vote Per Voter** | The `status` flag prevents duplicate voting; enforced inside `cast_vote` |
| **Transaction Safety** | Critical operations (`register_user`, `cast_vote`, `reset_votes`) use transactions with automatic rollback on errors |
| **Audit Logging** | Every login attempt and failed registration is recorded for accountability |
| **Vote History** | Each vote is logged in `vote_history` with voter name, group name, and timestamp |
| **Ranked Results** | `DENSE_RANK()` window function ranks parties, supporting ties |
| **Winner Detection** | `get_winner` returns all groups tied at the highest vote count |
| **Full Reset** | `reset_votes` clears all votes, statuses, and audit logs in a single transaction |

---

## Database Schema

### Tables

#### `users`
The central table storing both voters and groups/parties.

| Column | Type | Description |
|---|---|---|
| `id` | `INT AUTO_INCREMENT` | Primary key |
| `name` | `VARCHAR(255)` | Full name of user or group |
| `mobile` | `VARCHAR(15) UNIQUE` | Mobile number (used as login ID) |
| `address` | `TEXT` | Address |
| `password_hash` | `VARCHAR(255)` | SHA-256 hash of the password |
| `photo` | `VARCHAR(255)` | Photo filename |
| `role` | `TINYINT` | `0` = Voter, `1` = Group/Party |
| `status` | `TINYINT DEFAULT 0` | `0` = Not voted, `1` = Voted (for voters) |
| `votes` | `INT DEFAULT 0` | Vote count received (for groups) |
| `voted_at` | `DATETIME` | Timestamp when the voter cast their vote |
| `created_at` | `DATETIME` | Account creation timestamp |

---

#### `failed_registrations`
Logs every failed registration attempt.

| Column | Type | Description |
|---|---|---|
| `id` | `INT AUTO_INCREMENT` | Primary key |
| `mobile` | `VARCHAR(15)` | Mobile number that failed |
| `failed_reason` | `VARCHAR(255)` | Reason for failure |
| `failed_at` | `DATETIME` | Timestamp of failure |

---

#### `login_attempts`
Records every login attempt (successful or failed).

| Column | Type | Description |
|---|---|---|
| `id` | `INT AUTO_INCREMENT` | Primary key |
| `mobile` | `VARCHAR(15)` | Mobile number used |
| `success` | `TINYINT` | `1` = Success, `0` = Failure |
| `reason` | `VARCHAR(255)` | Descriptive reason |
| `attempt_time` | `DATETIME` | Timestamp of the attempt |

---

#### `vote_history`
Maintains a complete history of every vote cast.

| Column | Type | Description |
|---|---|---|
| `id` | `INT AUTO_INCREMENT` | Primary key |
| `voter_id` | `INT` | ID of the voter |
| `voter_name` | `VARCHAR(255)` | Name of the voter |
| `group_id` | `INT` | ID of the group voted for |
| `group_name` | `VARCHAR(255)` | Name of the group voted for |
| `votes` | `INT` | Group's vote count after this vote |
| `voted_at` | `DATETIME` | Timestamp of the vote |

---

### Views

#### `view_groups`
A quick view of all groups/parties and their current vote counts.

```sql
SELECT id, name, photo, votes FROM users WHERE role = 1;
```

#### `ranked_results`
Ranks all groups by votes using `DENSE_RANK()`, supporting ties.

```sql
SELECT id, name, votes,
       DENSE_RANK() OVER (ORDER BY votes DESC) AS rank_position
FROM users WHERE role = 1;
```

---

## Stored Procedures

| # | Procedure | Parameters | Purpose |
|---|---|---|---|
| 1 | `register_user` | `name, mobile, address, password, photo, role` | Registers a new voter or group with full validation |
| 2 | `login_user` | `mobile, password, role` | Authenticates a user and logs the attempt |
| 3 | `cast_vote` | `voter_id, group_id` | Casts a vote with 5-layer validation |
| 4 | `get_profile` | `user_id` | Retrieves a user's profile details |
| 5 | `get_groups` | *(none)* | Lists all groups/parties sorted by votes |
| 6 | `get_results` | *(none)* | Returns election results (party name + total votes) |
| 7 | `get_winner` | *(none)* | Returns the group(s) with the highest votes |
| 8 | `reset_votes` | *(none)* | Resets all votes, statuses, and audit tables |
| 9 | `list_users` | *(none)* | Lists all users in the system |
| 10 | `list_login_attempts` | *(none)* | Shows the last 100 login attempts |

### Validation Flow in `cast_vote`

The voting procedure performs **5 sequential checks** before recording a vote:

```
1. Does the voter exist?        → "voter not found"
2. Is their role = 0 (voter)?   → "provided id is not a voter"
3. Have they already voted?     → "voter has already voted"
4. Does the group exist?        → "group not found"
5. Is the group's role = 1?     → "provided id is not a group"
```

Only if all 5 checks pass does the procedure:
- Mark the voter as `status = 1` (voted)
- Increment the group's `votes` by 1
- Insert a record into `vote_history`
- All within a single transaction

---

## Setup & Installation

### Prerequisites

- **MySQL 8.0+** (required for `DENSE_RANK()` window function)

### Steps

1. **Open MySQL CLI or a GUI client** (MySQL Workbench, phpMyAdmin, DBeaver, etc.)

2. **Run the SQL script**:
   ```bash
   mysql -u root -p < voting2.sql
   ```
   This will:
   - Drop and recreate the `voting2` database
   - Create all 4 tables
   - Create 2 views
   - Create 10 stored procedures
   - Insert 5 sample users (2 voters + 3 groups)

3. **Verify installation**:
   ```sql
   USE voting2;
   CALL list_users();
   ```

---

## Usage Examples

### Register a New Voter

```sql
CALL register_user('Amit Sharma', '9000000003', 'Pune', 'mypassword', 'amit.jpg', 0);
```

### Register a New Group/Party

```sql
CALL register_user('Group D', '8000000004', 'Hyderabad', 'grouppass', 'g4.jpg', 1);
```

### Login

```sql
-- Voter login
CALL login_user('9000000001', 'vpass1', 0);

-- Group login
CALL login_user('8000000001', 'gpass1', 1);
```

### Cast a Vote

```sql
-- Voter 1 votes for Group A (id = 3)
CALL cast_vote(1, 3);

-- Voter 2 votes for Group B (id = 4)
CALL cast_vote(2, 4);
```

### View Results

```sql
-- Tabular results
CALL get_results();

-- Ranked results with positions
SELECT * FROM ranked_results;

-- Get the winner(s)
CALL get_winner();
```

### View Profile

```sql
CALL get_profile(1);
```

### Admin Operations

```sql
-- List all users
CALL list_users();

-- View login audit trail
CALL list_login_attempts();

-- Reset everything (votes, statuses, history, logs)
CALL reset_votes();
```

---

## Sample Data

The script pre-loads the following test data:

| ID | Name | Mobile | Role | Password |
|---|---|---|---|---|
| 1 | voter one | 9000000001 | Voter (0) | `vpass1` |
| 2 | voter two | 9000000002 | Voter (0) | `vpass2` |
| 3 | group a | 8000000001 | Group (1) | `gpass1` |
| 4 | group b | 8000000002 | Group (1) | `gpass2` |
| 5 | group c | 8000000003 | Group (1) | `gpass3` |

---

## Security Considerations

| Aspect | Implementation | Note |
|---|---|---|
| **Password Storage** | SHA-256 via `SHA2()` | Consider using `bcrypt` at the application layer for production use |
| **Duplicate Voting** | `status` flag checked in `cast_vote` | Enforced at database level |
| **SQL Injection** | Parameterized via stored procedure inputs | Safe when called with prepared statements from application code |
| **Audit Trail** | `login_attempts` + `failed_registrations` | Enables monitoring of suspicious activity |
| **Transaction Integrity** | `START TRANSACTION` + `ROLLBACK` on exception | Prevents partial data corruption |

> ⚠️ **Production Note**: SHA-256 is a fast hash and is not ideal for password hashing in production. Use adaptive hashing algorithms like **bcrypt**, **scrypt**, or **Argon2** at the application layer for better security against brute-force attacks.

---

## Tech Stack

| Component | Technology |
|---|---|
| Database | MySQL 8.0+ |
| Hashing | SHA-256 (`SHA2()` function) |
| Ranking | `DENSE_RANK()` window function |
| Transaction Control | `START TRANSACTION`, `COMMIT`, `ROLLBACK` |
| Error Handling | `DECLARE EXIT/CONTINUE HANDLER FOR SQLEXCEPTION` |

---

## Entity Relationship Diagram

```
┌──────────────────────┐
│       users          │
│──────────────────────│
│ id (PK)              │
│ name                 │
│ mobile (UNIQUE)      │
│ address              │
│ password_hash        │
│ photo                │
│ role (0=Voter,1=Grp) │
│ status               │
│ votes                │
│ voted_at             │
│ created_at           │
└──────┬───────────────┘
       │
       │ voter_id / group_id
       ▼
┌──────────────────────┐     ┌────────────────────────┐     ┌────────────────────────┐
│    vote_history      │     │    login_attempts      │     │  failed_registrations  │
│──────────────────────│     │────────────────────────│     │────────────────────────│
│ id (PK)              │     │ id (PK)                │     │ id (PK)                │
│ voter_id (→users.id) │     │ mobile                 │     │ mobile                 │
│ voter_name           │     │ success                │     │ failed_reason          │
│ group_id (→users.id) │     │ reason                 │     │ failed_at              │
│ group_name           │     │ attempt_time           │     └────────────────────────┘
│ votes                │     └────────────────────────┘
│ voted_at             │
└──────────────────────┘
```

---

## License

This project is for educational purposes.
