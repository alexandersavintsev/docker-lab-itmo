#!/bin/sh
set -eu

: "${LAB_USER_PASSWORD:?LAB_USER_PASSWORD must be set}"
printf 'student:%s\n' "$LAB_USER_PASSWORD" | chpasswd
unset LAB_USER_PASSWORD

exec jupyterhub -f /srv/jupyterhub/jupyterhub_config.py
