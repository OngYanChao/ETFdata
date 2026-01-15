import os
from dotenv import load_dotenv
from sqlalchemy import create_engine, text
import pandas as pd
import snowflake.connector as snow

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

con = snow.connect(
    user = user,
    password = pat_token,
    account = account,
    role = role,
    schema = schema,
    warehouse = warehouse,
    database = database
)

cs = con.cursor()

q = "SELECT * FROM COREDATABASE.JARVIS.LSEG_ETFBASE LIMIT 5;"

result = cs.execute(q).fetch_pandas_all()

print(result)


# Create SQLAlchemy engine with PAT (Personal Access Token) authentication
# https://docs.sqlalchemy.org/en/20/core/engines.html
# engine = create_engine(
#     f"snowflake://{user}:{pat_token}@{account}/{database}/{schema}"
#     f"?warehouse={warehouse}&role={role}"
# )
# This is a multi-line f-string that constructs a database URL in the format:
# snowflake://USER@ACCOUNT/DATABASE/SCHEMA?warehouse=WAREHOUSE&role=ROLE

# recall that this is typehinting, where "sql: str" is a hint on what type of variable "sql" should be
# "->" gives a hint on what the object type the function should return
# def query(sql: str) -> pd.DataFrame:
#     """Execute a SQL query and return results as a DataFrame."""
#     with engine.connect() as conn:
#         result = pd.read_sql(text(sql), conn)
#     return result
# SQLAlchemy requires SQL strings to be explicitly wrapped in text() to distinguish between raw SQL strings and SQLAlchemy's ORM expressions

# if __name__ == "__main__":
#     # Test query
#     df = query("SELECT * FROM COREDATABASE.JARVIS.LSEG_ETFBASE LIMIT 5;")
#     print(df)

