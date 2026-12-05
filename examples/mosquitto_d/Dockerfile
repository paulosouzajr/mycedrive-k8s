FROM ubuntu:24.04

RUN apt-get update \
  && apt-get install -y --no-install-recommends python3 python3-pip mosquitto mosquitto-clients \
  && rm -rf /var/lib/apt/lists/*

COPY requirements.txt /tmp/requirements.txt
RUN python3 -m pip install --break-system-packages --no-cache-dir -r /tmp/requirements.txt

VOLUME ["/mosquitto/data", "/mosquitto/log", "/dmtcp"]

# Set up the entry point script and default command
COPY docker-entrypoint.sh /
COPY init.py /

RUN chmod 777 /docker-entrypoint.sh
ENTRYPOINT ["/docker-entrypoint.sh"]

EXPOSE 1883 9001

#CMD ["/dmtcp/bin/dmtcp_launch", "-j", "/usr/sbin/mosquitto"]
#CMD ["sleep", "100000"]
