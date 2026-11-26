-- Creates the dookug Oracle schema, users, and roles
-- Must be run with the Oracle DB administrator user
-- Replace <dookug_password>, <dookug_service_password>, and <tablespace_name> with actual values before running this script


CREATE ROLE dookug_read;
CREATE ROLE dookug_write;
CREATE ROLE dookug_exec;

GRANT dookug_read TO dookug_write;
GRANT dookug_write TO dookug_exec;


CREATE USER dookug IDENTIFIED BY "<dookug_password>";
ALTER USER dookug DEFAULT TABLESPACE <tablespace_name> TEMPORARY TABLESPACE TEMP QUOTA UNLIMITED ON <tablespace_name>;

GRANT CONNECT TO dookug;
GRANT RESOURCE TO dookug;
ALTER USER dookug DEFAULT ROLE ALL;
GRANT CREATE VIEW TO dookug;


CREATE USER dookug_service IDENTIFIED BY "<dookug_service_password>";
ALTER USER dookug_service DEFAULT TABLESPACE <tablespace_name> TEMPORARY TABLESPACE TEMP QUOTA UNLIMITED ON <tablespace_name>;

GRANT CREATE SESSION TO dookug_service;
GRANT dookug_exec TO dookug_service;
ALTER USER dookug_service DEFAULT ROLE ALL;

