FROM postgres:18.6
COPY vector.deb /tmp/vector.deb
RUN echo "0d2f573c2c33e03b32010d9ca89cf3a8c84d2e990f530ac3560cdb54f032788e  /tmp/vector.deb" | sha256sum -c - && dpkg -i /tmp/vector.deb
