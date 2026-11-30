-- =============================================================================
-- MariaDB Initialization Script
-- Runs once on first container startup when /var/lib/mysql is empty.
-- Note: MARIADB_ROOT_PASSWORD, MARIADB_USER, MARIADB_PASSWORD, and
--       MARIADB_DATABASE are already handled by the official image entrypoint.
--       This script adds extra security hardening on top.
-- =============================================================================

-- ---------------------------------------------------------------------------
-- 1. Remove anonymous accounts (security hardening)
-- ---------------------------------------------------------------------------
DELETE FROM mysql.user WHERE User = '';

-- ---------------------------------------------------------------------------
-- 2. Remove remote root access — root should only connect via local socket
-- ---------------------------------------------------------------------------
DELETE FROM mysql.user WHERE User = 'root' AND Host NOT IN ('localhost', '127.0.0.1', '::1');

-- ---------------------------------------------------------------------------
-- 3. Drop the test database that ships with MySQL/MariaDB
-- ---------------------------------------------------------------------------
DROP DATABASE IF EXISTS test;
DELETE FROM mysql.db WHERE Db = 'test' OR Db = 'test\\_%';

-- ---------------------------------------------------------------------------
-- 4. Grant application user full access to the accounts database
--    (MARIADB_USER=admin is created by the entrypoint; we just grant here)
-- ---------------------------------------------------------------------------
GRANT ALL PRIVILEGES ON accounts.* TO 'admin'@'%';

-- ---------------------------------------------------------------------------
-- 5. Reload privilege tables
-- ---------------------------------------------------------------------------
FLUSH PRIVILEGES;
