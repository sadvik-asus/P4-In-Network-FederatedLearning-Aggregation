/*
 * In-Network Aggregation for Federated Learning
 * 
 * This program implements a custom accumulator in the data plane.
 * It intercepts UDP packets on a specific port, extracts quantized 
 * gradients, sums them in registers, and only forwards the packet
 * to the Parameter Server once all workers have contributed.
 */

#include <core.p4>
#include <v1model.p4>

const bit<16> TYPE_IPV4 = 0x0800;
const bit<8>  TYPE_UDP  = 17;
const bit<16> FL_PORT   = 5555;
const bit<32> TOTAL_WORKERS = 3; // We expect 3 workers in this prototype

/*************************************************************************
*********************** H E A D E R S  ***********************************
*************************************************************************/

typedef bit<9>  egressSpec_t;
typedef bit<48> macAddr_t;
typedef bit<32> ip4Addr_t;

header ethernet_t {
    macAddr_t dstAddr;
    macAddr_t srcAddr;
    bit<16>   etherType;
}

header ipv4_t {
    bit<4>    version;
    bit<4>    ihl;
    bit<8>    diffserv;
    bit<16>   totalLen;
    bit<16>   identification;
    bit<3>    flags;
    bit<13>   fragOffset;
    bit<8>    ttl;
    bit<8>    protocol;
    bit<16>   hdrChecksum;
    ip4Addr_t srcAddr;
    ip4Addr_t dstAddr;
}

header udp_t {
    bit<16> srcPort;
    bit<16> dstPort;
    bit<16> length_;
    bit<16> checksum;
}

// Our custom Federated Learning Header
header fl_update_t {
    bit<32> worker_id;
    bit<32> param_index;
    bit<32> w1;
    bit<32> w2;
    bit<32> w3;
    bit<32> w4;
}

struct metadata {
    bit<32> sum_w1;
    bit<32> sum_w2;
    bit<32> sum_w3;
    bit<32> sum_w4;
    bit<32> worker_count;
}

struct headers {
    ethernet_t   ethernet;
    ipv4_t       ipv4;
    udp_t        udp;
    fl_update_t  fl;
}

/*************************************************************************
*********************** P A R S E R  *************************************
*************************************************************************/

parser MyParser(packet_in packet,
                out headers hdr,
                inout metadata meta,
                inout standard_metadata_t standard_metadata) {

    state start {
        transition parse_ethernet;
    }

    state parse_ethernet {
        packet.extract(hdr.ethernet);
        transition select(hdr.ethernet.etherType) {
            TYPE_IPV4: parse_ipv4;
            default: accept;
        }
    }

    state parse_ipv4 {
        packet.extract(hdr.ipv4);
        transition select(hdr.ipv4.protocol) {
            TYPE_UDP: parse_udp;
            default: accept;
        }
    }

    state parse_udp {
        packet.extract(hdr.udp);
        transition select(hdr.udp.dstPort) {
            FL_PORT: parse_fl;
            default: accept;
        }
    }

    state parse_fl {
        packet.extract(hdr.fl);
        transition accept;
    }
}

/*************************************************************************
*********************** C H E C K S U M    V E R I F I C A T I O N *******
*************************************************************************/

control MyVerifyChecksum(inout headers hdr, inout metadata meta) {   
    apply {  }
}

/*************************************************************************
*********************** I N G R E S S ************************************
*************************************************************************/

control MyIngress(inout headers hdr,
                  inout metadata meta,
                  inout standard_metadata_t standard_metadata) {
    
    // Routing table for normal forwarding
    action drop() {
        mark_to_drop(standard_metadata);
    }
    
    action ipv4_forward(macAddr_t dstAddr, egressSpec_t port) {
        standard_metadata.egress_spec = port;
        hdr.ethernet.srcAddr = hdr.ethernet.dstAddr;
        hdr.ethernet.dstAddr = dstAddr;
        hdr.ipv4.ttl = hdr.ipv4.ttl - 1;
    }

    table ipv4_lpm {
        key = {
            hdr.ipv4.dstAddr: lpm;
        }
        actions = {
            ipv4_forward;
            drop;
            NoAction;
        }
        size = 1024;
        default_action = drop();
    }

    // Registers to store state
    // Assume max 1024 parameters for this prototype
    register<bit<32>>(1024) reg_w1;
    register<bit<32>>(1024) reg_w2;
    register<bit<32>>(1024) reg_w3;
    register<bit<32>>(1024) reg_w4;
    register<bit<32>>(1024) reg_count;

    apply {
        if (hdr.ipv4.isValid()) {
            // Standard forwarding
            ipv4_lpm.apply();

            // Aggregation Logic for FL Packets
            if (hdr.fl.isValid()) {
                bit<32> p_idx = hdr.fl.param_index;

                // Read current values
                reg_w1.read(meta.sum_w1, p_idx);
                reg_w2.read(meta.sum_w2, p_idx);
                reg_w3.read(meta.sum_w3, p_idx);
                reg_w4.read(meta.sum_w4, p_idx);
                reg_count.read(meta.worker_count, p_idx);

                // Add incoming to current
                meta.sum_w1 = meta.sum_w1 + hdr.fl.w1;
                meta.sum_w2 = meta.sum_w2 + hdr.fl.w2;
                meta.sum_w3 = meta.sum_w3 + hdr.fl.w3;
                meta.sum_w4 = meta.sum_w4 + hdr.fl.w4;
                meta.worker_count = meta.worker_count + 1;

                if (meta.worker_count >= TOTAL_WORKERS) {
                    // We have received weights from all workers
                    // Write back the final aggregated sums to the packet
                    hdr.fl.w1 = meta.sum_w1;
                    hdr.fl.w2 = meta.sum_w2;
                    hdr.fl.w3 = meta.sum_w3;
                    hdr.fl.w4 = meta.sum_w4;
                    
                    // The worker ID on the outgoing packet will identify it as an aggregated packet, 0 means aggregated
                    hdr.fl.worker_id = 0;

                    // Reset registers for this param_index for the next epoch iteration
                    reg_w1.write(p_idx, 0);
                    reg_w2.write(p_idx, 0);
                    reg_w3.write(p_idx, 0);
                    reg_w4.write(p_idx, 0);
                    reg_count.write(p_idx, 0);

                    // Forward it based on the table rule (already applied)
                } else {
                    // Still waiting for others. Store the intermediate sum.
                    reg_w1.write(p_idx, meta.sum_w1);
                    reg_w2.write(p_idx, meta.sum_w2);
                    reg_w3.write(p_idx, meta.sum_w3);
                    reg_w4.write(p_idx, meta.sum_w4);
                    reg_count.write(p_idx, meta.worker_count);

                    // Drop the packet to reduce network bottlenecks
                    drop();
                }
            }
        }
    }
}

/*************************************************************************
*********************** E G R E S S **************************************
*************************************************************************/

control MyEgress(inout headers hdr,
                 inout metadata meta,
                 inout standard_metadata_t standard_metadata) {
    apply {  }
}

/*************************************************************************
*********************** C H E C K S U M    C O M P U T E *****************
*************************************************************************/

control MyComputeChecksum(inout headers  hdr, inout metadata meta) {
     apply {
        update_checksum(
            hdr.ipv4.isValid(),
            { hdr.ipv4.version,
              hdr.ipv4.ihl,
              hdr.ipv4.diffserv,
              hdr.ipv4.totalLen,
              hdr.ipv4.identification,
              hdr.ipv4.flags,
              hdr.ipv4.fragOffset,
              hdr.ipv4.ttl,
              hdr.ipv4.protocol,
              hdr.ipv4.srcAddr,
              hdr.ipv4.dstAddr },
            hdr.ipv4.hdrChecksum,
            HashAlgorithm.csum16);
    }
}

/*************************************************************************
*********************** D E P A R S E R **********************************
*************************************************************************/

control MyDeparser(packet_out packet, in headers hdr) {
    apply {
        packet.emit(hdr.ethernet);
        packet.emit(hdr.ipv4);
        packet.emit(hdr.udp);
        packet.emit(hdr.fl);
    }
}

/*************************************************************************
*********************** S W I T C H **************************************
*************************************************************************/

V1Switch(
MyParser(),
MyVerifyChecksum(),
MyIngress(),
MyEgress(),
MyComputeChecksum(),
MyDeparser()
) main;
