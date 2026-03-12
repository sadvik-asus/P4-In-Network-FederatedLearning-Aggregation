#!/usr/bin/env python3
import sys
import time
import random
import argparse
from scapy.all import Packet, IntField, SignedIntField, Ether, IP, UDP, sendp, get_if_hwaddr, get_if_list

class FL_Update(Packet):
    name = "FL_Update"
    fields_desc = [
        IntField("worker_id", 0),
        IntField("param_index", 0),
        SignedIntField("w1", 0),
        SignedIntField("w2", 0),
        SignedIntField("w3", 0),
        SignedIntField("w4", 0)
    ]

def get_if():
    ifs=get_if_list()
    iface=None
    for i in get_if_list():
        if "eth0" in i:
            iface=i
            break;
    if not iface:
        print("Cannot find eth0 interface")
        exit(1)
    return iface

def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--id', type=int, required=True, help="Worker ID (1, 2, or 3)")
    parser.add_argument('--epochs', type=int, default=1, help="Number of training loops")
    args = parser.parse_args()

    iface = get_if()
    print(f"Starting Worker {args.id} on interface {iface}")

    # Parameter server IP
    dst_ip = "10.0.0.4"
    
    # We'll quantize floating points by multiplying by 1000
    # E.g. Weight 0.125 => 125
    SCALE = 1000

    for epoch in range(args.epochs):
        print(f"\n--- Epoch {epoch+1} ---")
        
        # Simulate 5 chunks (param indices 0 to 4) of weights. 
        # Each chunk has 4 weights.
        for chunk in range(5):
            # Generate dummy "gradients"
            raw_w1 = random.uniform(-1.0, 1.0)
            raw_w2 = random.uniform(-1.0, 1.0)
            raw_w3 = random.uniform(-1.0, 1.0)
            raw_w4 = random.uniform(-1.0, 1.0)

            # Quantize
            q_w1 = int(raw_w1 * SCALE)
            q_w2 = int(raw_w2 * SCALE)
            q_w3 = int(raw_w3 * SCALE)
            q_w4 = int(raw_w4 * SCALE)

            print(f"Index {chunk}: Sending Q-Weights ({(raw_w1):.3f}, {(raw_w2):.3f}, {(raw_w3):.3f}, {(raw_w4):.3f}) -> P4ints: ({q_w1}, {q_w2}, {q_w3}, {q_w4})")

            pkt = Ether(src=get_if_hwaddr(iface), dst='ff:ff:ff:ff:ff:ff')
            pkt = pkt / IP(dst=dst_ip) / UDP(dport=5555, sport=1234)
            pkt = pkt / FL_Update(worker_id=args.id, 
                                  param_index=chunk, 
                                  w1=q_w1, w2=q_w2, w3=q_w3, w4=q_w4)
            
            sendp(pkt, iface=iface, verbose=False)
            time.sleep(0.5)

    print("Sent all gradients.")

if __name__ == '__main__':
    main()
