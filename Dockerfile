# Container Environment for P4-FL-Aggregator
FROM ubuntu:20.04

ENV DEBIAN_FRONTEND=noninteractive

# Update and install basic tools including gnupg and curl
RUN apt-get update && \
    apt-get install -y --no-install-recommends \
    curl \
    gnupg2 \
    ca-certificates \
    iproute2 \
    net-tools \
    tcpdump \
    python-is-python3 \
    python3-pip \
    mininet \
    help2man \
    build-essential \
    git \
    sudo \
    && rm -rf /var/lib/apt/lists/*

# Add P4 Repository and install P4 tools
RUN echo 'deb [trusted=yes] http://download.opensuse.org/repositories/home:/p4lang/xUbuntu_20.04/ /' | tee /etc/apt/sources.list.d/home:p4lang.list && \
    curl -fsSL https://download.opensuse.org/repositories/home:p4lang/xUbuntu_20.04/Release.key | gpg --dearmor | tee /etc/apt/trusted.gpg.d/home_p4lang.gpg > /dev/null && \
    apt-get update -y --allow-insecure-repositories || true && \
    apt-get install -y --no-install-recommends --allow-unauthenticated \
    p4lang-p4c \
    p4lang-bmv2 \
    p4lang-pi \
    && rm -rf /var/lib/apt/lists/*

# Install Scapy for packet generation
RUN pip3 install scapy psutil crcmod

# Install Mininet from source because the pip version is broken/missing modules
RUN git clone https://github.com/mininet/mininet.git /mininet-src && \
    cd /mininet-src && \
    make install

# Install p4-utils to provide the `p4run` command
RUN git clone https://github.com/nsg-ethz/p4-utils.git /p4-utils && \
    cd /p4-utils && \
    ./install.sh

WORKDIR /app
COPY . /app

# Create custom Mininet runner to bypass broken p4run command for the user
RUN echo 'from p4utils.mininetlib.network_API import NetworkAPI\n\
import os\n\
\n\
net = NetworkAPI()\n\
net.setLogLevel("info")\n\
\n\
net.addP4Switch("s1")\n\
\n\
net.setP4Source("s1", "./p4/aggregator.p4")\n\
net.setP4CliInput("s1", "./controller/s1-commands.txt")\n\
\n\
net.addHost("h1")\n\
net.addHost("h2")\n\
net.addHost("h3")\n\
net.addHost("h4")\n\
\n\
net.addLink("s1", "h1")\n\
net.addLink("s1", "h2")\n\
net.addLink("s1", "h3")\n\
net.addLink("s1", "h4")\n\
\n\
net.assignmentStrategy = "l2"\n\
\n\
net.enableCli()\n\
net.startNetwork()\n' > /app/run_mininet.py

CMD ["/bin/bash"]
