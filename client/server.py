#!/usr/bin/env python3
import sys
import struct
from scapy.all import Packet, IntField, SignedIntField, sniff, bind_layers, UDP

class FL_Update(Packet):
    name = "FL_Update"
    fields_desc = [
        SignedIntField("worker_id", 0),
        SignedIntField("param_index", 0),
        SignedIntField("w1", 0),
        SignedIntField("w2", 0),
        SignedIntField("w3", 0),
        SignedIntField("w4", 0)
    ]

# Bind the custom Header to UDP port 5555
bind_layers(UDP, FL_Update, dport=5555)

SCALE = 1000.0

def dequantize(int_val):
    # Convert unsigned 32-bit int back to signed 32-bit if it overflowed half
    # Because Scapy parses SignedIntField as unsigned by default or varies
    # We handle negative values manually just in case
    signed_val = struct.unpack("i", struct.pack("I", int_val & 0xFFFFFFFF))[0]
    return signed_val / SCALE

def handle_pkt(pkt):
    if FL_Update in pkt:
        fl = pkt[FL_Update]
        
        # In our P4 program, we set worker_id = 0 when it's an aggregated packet
        pkt_type = "AGGREGATED" if fl.worker_id == 0 else f"RAW (Worker {fl.worker_id})"
        
        print(f"\n[+] Received {pkt_type} Packet")
        print(f"    Param Index : {fl.param_index}")
        
        # Dequantize back to float
        w1_f = dequantize(fl.w1)
        w2_f = dequantize(fl.w2)
        w3_f = dequantize(fl.w3)
        w4_f = dequantize(fl.w4)
        
        print(f"    Aggregated P4 Ints : {fl.w1}, {fl.w2}, {fl.w3}, {fl.w4}")
        print(f"    Dequantized Floats : {w1_f:.3f}, {w2_f:.3f}, {w3_f:.3f}, {w4_f:.3f}")


def main():
    print("Parameter Server started. Listening for aggregated updates on UDP port 5555...")
    # Sniff on all interfaces (or specify 'eth0' if needed)
    sniff(filter="udp port 5555", prn=handle_pkt)

if __name__ == '__main__':
    main()
