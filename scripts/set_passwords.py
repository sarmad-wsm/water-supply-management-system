<<<<<<< HEAD
from getpass import getpass
import psycopg
from argon2 import PasswordHasher

ph = PasswordHasher()

print("Connect as your admin/owner database user (not api_user).")
host = input("Host [localhost]: ").strip() or "localhost"
port = input("Port [5432]: ").strip() or "5432"
dbname = input("Database name: ").strip()
user = input("Admin username [postgres]: ").strip() or "postgres"
db_password = getpass("Admin password: ")

conn = psycopg.connect(host=host, port=port, dbname=dbname, user=user, password=db_password)

rows = conn.execute("SELECT employee_id, name FROM employee ORDER BY employee_id").fetchall()
for emp_id, name in rows:
    username = input(f"\n[{emp_id}] {name} - app username (blank to skip): ").strip()
    if not username:
        continue
    password = getpass("  app password: ")
    conn.execute(
        "UPDATE employee SET username = %s, password_hash = %s WHERE employee_id = %s",
        (username, ph.hash(password), emp_id),
    )

conn.commit()
=======
from getpass import getpass
import psycopg
from argon2 import PasswordHasher

ph = PasswordHasher()

print("Connect as your admin/owner database user (not api_user).")
host = input("Host [localhost]: ").strip() or "localhost"
port = input("Port [5432]: ").strip() or "5432"
dbname = input("Database name: ").strip()
user = input("Admin username [postgres]: ").strip() or "postgres"
db_password = getpass("Admin password: ")

conn = psycopg.connect(host=host, port=port, dbname=dbname, user=user, password=db_password)

rows = conn.execute("SELECT employee_id, name FROM employee ORDER BY employee_id").fetchall()
for emp_id, name in rows:
    username = input(f"\n[{emp_id}] {name} - app username (blank to skip): ").strip()
    if not username:
        continue
    password = getpass("  app password: ")
    conn.execute(
        "UPDATE employee SET username = %s, password_hash = %s WHERE employee_id = %s",
        (username, ph.hash(password), emp_id),
    )

conn.commit()
>>>>>>> 31cc8af (connecting database)
print("\nDone.")