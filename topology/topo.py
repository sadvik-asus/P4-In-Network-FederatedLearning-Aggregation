import sys
from mininet.net import Mininet
from mininet.topo import Topo
from mininet.log import setLogLevel, info
from mininet.cli import CLI
from p4_mininet import P4Switch, P4Host # Assuming standard p4-utils/tutorials

import os
from time import sleep

class SingleSwitchTopo(Topo):
    def __init__(self, sw_path, json_path, thrift_port, **opts):
        Topo.__init__(self, **opts)

        switch = self.addSwitch('s1',
                                sw_path=sw_path,
                                json_path=json_path,
                                thrift_port=thrift_port,
                                pcap_dump=False)

        # Worker 1
        h1 = self.addHost('h1', ip='10.0.0.1/24', mac='00:00:00:00:00:01')
        self.addLink(h1, switch, port1=0, port2=1)

        # Worker 2
        h2 = self.addHost('h2', ip='10.0.0.2/24', mac='00:00:00:00:00:02')
        self.addLink(h2, switch, port1=0, port2=2)

        # Worker 3
        h3 = self.addHost('h3', ip='10.0.0.3/24', mac='00:00:00:00:00:03')
        self.addLink(h3, switch, port1=0, port2=3)

        # Parameter Server
        h4 = self.addHost('h4', ip='10.0.0.4/24', mac='00:00:00:00:00:04')
        self.addLink(h4, switch, port1=0, port2=4)

def main():
    # If the user has p4-utils or the standard p4lang mininet wrapper
    # we'll build the topology.
    topo = SingleSwitchTopo('simple_switch', '../p4/aggregator.json', 9090)
    net = Mininet(topo=topo, host=P4Host, switch=P4Switch, controller=None)
    
    net.start()

    # Load routing table entries into S1
    info(">>> Configuring s1 via simple_switch_CLI\n")
    os.system("simple_switch_CLI --thrift-port 9090 < ../controller/s1-commands.txt")

    info(">>> Starting CLI...\n")
    CLI(net)
    net.stop()

if __name__ == '__main__':
    setLogLevel('info')
    main()
