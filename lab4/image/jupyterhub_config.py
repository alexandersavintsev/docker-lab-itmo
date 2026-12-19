import os

from sqlalchemy.engine import URL
from traitlets.config import get_config

c = get_config()
c.JupyterHub.bind_url = "http://0.0.0.0:8000"
c.JupyterHub.db_url = URL.create(
    "postgresql+psycopg2",
    username=os.environ["POSTGRES_USER"],
    password=os.environ["POSTGRES_PASSWORD"],
    host=os.environ["PGHOST"],
    port=int(os.environ["PGPORT"]),
    database=os.environ["HUB_DB"],
).render_as_string(hide_password=False)
c.JupyterHub.authenticator_class = "pam"
c.Authenticator.allowed_users = {"student"}
c.Spawner.default_url = "/lab"
