import pymysql

# Django's MySQL backend expects "mysqlclient"; PyMySQL works as a drop-in.
pymysql.install_as_MySQLdb()
from .celery_app import app as celery_app

__all__ = ('celery_app',)
