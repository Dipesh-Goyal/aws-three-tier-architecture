import json
import os
import boto3
import pymysql
from flask import Flask, jsonify

app = Flask(__name__)

# Configure via environment variables or replace all placeholders before deployment
SECRET_NAME = os.getenv("SECRET_NAME", "<YOUR_SECRET_NAME>")
REGION_NAME = os.getenv("AWS_REGION", "<YOUR_AWS_REGION>")
DB_HOST = os.getenv("DB_HOST", "<YOUR_RDS_ENDPOINT>")
DB_PORT = os.getenv("DB_PORT", "<YOUR_DB_PORT>")
DB_NAME = os.getenv("DB_NAME", "<YOUR_DB_NAME>")
APP_HOST = os.getenv("APP_HOST", "<YOUR_APP_HOST>")
APP_PORT = os.getenv("APP_PORT", "<YOUR_APP_PORT>")


def get_db_credentials():
    """Fetch database credentials dynamically from AWS Secrets Manager using EC2 IAM Role."""
    client = boto3.client("secretsmanager", region_name=REGION_NAME)
    response = client.get_secret_value(SecretId=SECRET_NAME)
    return json.loads(response["SecretString"])


@app.route("/api/health")
def db_check():
    conn = None
    try:
        creds = get_db_credentials()
        # Support both custom secrets (with host/port/dbname) and RDS-managed secrets (username/password only)
        db_host = creds.get("host") or creds.get("endpoint") or DB_HOST
        db_port = int(creds.get("port") or DB_PORT)
        db_name = creds.get("dbname") or DB_NAME

        conn = pymysql.connect(
            host=db_host,
            user=creds["username"],
            password=creds["password"],
            port=db_port,
            database=db_name,
            connect_timeout=5,
        )
        with conn.cursor() as cursor:
            cursor.execute("SELECT VERSION(), NOW();")
            version, server_time = cursor.fetchone()

        return jsonify({
            "status": "3-Tier Connection Successful (via Secrets Manager)!",
            "rds_mysql_version": version,
            "db_server_time": str(server_time),
        }), 200
    except Exception as e:
        return jsonify({
            "status": "Database Connection Failed",
            "error": repr(e),
        }), 500
    finally:
        if conn:
            conn.close()


if __name__ == "__main__":
    app.run(host=APP_HOST, port=int(APP_PORT))
