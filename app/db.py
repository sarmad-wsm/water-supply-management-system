<<<<<<< HEAD
from psycopg_pool import ConnectionPool
from psycopg.rows import dict_row
from .config import settings

pool = ConnectionPool(settings.database_url, min_size=1, max_size=5,
                      kwargs={"row_factory": dict_row}, open=True)

def fetch_all(sql, params=None):
    with pool.connection() as conn:
        return conn.execute(sql, params).fetchall()

def fetch_one(sql, params=None):
    with pool.connection() as conn:
        return conn.execute(sql, params).fetchone()

def execute(sql, params=None):
    with pool.connection() as conn:
=======
from psycopg_pool import ConnectionPool
from psycopg.rows import dict_row
from .config import settings

pool = ConnectionPool(settings.database_url, min_size=1, max_size=5,
                      kwargs={"row_factory": dict_row}, open=True)

def fetch_all(sql, params=None):
    with pool.connection() as conn:
        return conn.execute(sql, params).fetchall()

def fetch_one(sql, params=None):
    with pool.connection() as conn:
        return conn.execute(sql, params).fetchone()

def execute(sql, params=None):
    with pool.connection() as conn:
>>>>>>> 31cc8af (connecting database)
        conn.execute(sql, params)