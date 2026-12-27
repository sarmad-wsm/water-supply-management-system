\set ON_ERROR_STOP on
DROP SCHEMA public CASCADE;
CREATE SCHEMA public;
\ir demo.sql
SET search_path = public;
\ir after_load.sql
