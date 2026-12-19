FROM jupyterhub/jupyterhub:5.4.4-3

USER root
RUN python3 -m pip install --no-cache-dir --break-system-packages \
      jupyterlab==4.5.7 psycopg2-binary==2.9.11 \
    && useradd --create-home --shell /bin/bash student

WORKDIR /srv/jupyterhub
COPY jupyterhub_config.py .
COPY entrypoint.sh /usr/local/bin/lab4-start
RUN sed -i 's/\r$//' /usr/local/bin/lab4-start

ENTRYPOINT ["/bin/sh", "/usr/local/bin/lab4-start"]
