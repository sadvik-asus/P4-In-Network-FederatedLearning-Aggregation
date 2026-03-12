from p4utils.mininetlib.network_API import NetworkAPI
import os

net = NetworkAPI()
net.setLogLevel('info')

net.addP4Switch('s1')

net.setP4Source('s1', './p4/aggregator.p4')
net.setP4CliInput('s1', './controller/s1-commands.txt')

net.addHost('h1')
net.addHost('h2')
net.addHost('h3')
net.addHost('h4')

net.addLink('s1', 'h1')
net.addLink('s1', 'h2')
net.addLink('s1', 'h3')
net.addLink('s1', 'h4')

net.assignmentStrategy = 'l2'

net.enableCli()
net.startNetwork()
