-- Run once, as the owner. Replace the password first.
<<<<<<< HEAD
CREATE ROLE api_user LOGIN PASSWORD 'CHANGE_ME' CONNECTION LIMIT 10;
ALTER ROLE api_user SET statement_timeout = '5s';
ALTER ROLE api_user SET idle_in_transaction_session_timeout = '10s';
=======
CREATE ROLE api_user LOGIN PASSWORD 'password' CONNECTION LIMIT 10;
ALTER ROLE api_user SET statement_timeout = '5s';
ALTER ROLE api_user SET idle_in_transaction_session_timeout = '10s';


>>>>>>> 31cc8af (connecting database)
