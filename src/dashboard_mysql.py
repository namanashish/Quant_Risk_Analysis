from database import mysql_connect
from make_dashboard import build_dashboard
if __name__=='__main__':
    conn=mysql_connect()
    try: print(build_dashboard(conn))
    finally:conn.close()
