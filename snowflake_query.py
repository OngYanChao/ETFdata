import os
from dotenv import load_dotenv
from sqlalchemy import create_engine, text
import pandas as pd

# Load environment variables
# load_dotenv() reads variables from a .env file and sets them in os.environ
# os.environ in Python is a mapping object that represents the user’s OS environmental variables. It returns a dictionary having the user’s environmental variable as key and their values as value.
load_dotenv()

# Get connection parameters
# os.getenv() retrieve the value of an environment variable as a string. It is a safe method for accessing environment variables because it returns None (or a specified default value) if the variable does not exist, rather than raising a KeyError. 
account = os.getenv("SNOWFLAKE_ACCOUNT")
user = os.getenv("SNOWFLAKE_USER")
database = os.getenv("SNOWFLAKE_DATABASE")
schema = os.getenv("SNOWFLAKE_SCHEMA")
warehouse = os.getenv("SNOWFLAKE_WAREHOUSE")
role = os.getenv("SNOWFLAKE_ROLE")
pat_token = os.getenv("SNOWFLAKE_PAT")

# Create SQLAlchemy engine with PAT (Personal Access Token) authentication
engine = create_engine(
    f"snowflake://{user}@{account}/{database}/{schema}"
    f"?warehouse={warehouse}&role={role}",
    connect_args={
        "authenticator": "oauth",
        "token": pat_token,
    }
)


def query(sql: str) -> pd.DataFrame:
    """Execute a SQL query and return results as a DataFrame."""
    with engine.connect() as conn:
        result = pd.read_sql(text(sql), conn)
    return result


if __name__ == "__main__":
    # Test query
    df = query("SELECT * FROM COREDATABASE.JARVIS.LSEG_ETFBASE LIMIT 5;")
    print(df)
