# In-Network Intelligence for Federated Learning

This project uses P4 programmable switches to aggregate Federated Learning (FL) gradients directly in the data plane (In-Network Aggregation). Instead of all workers sending model updates to the parameter server, the network switch uses registers to accumulate the weights in transit. It drops intermediate packets to save bandwidth, forwarding only the final aggregated sum.

## Project Structure
* `p4/aggregator.p4`: The P4 data plane program. Extends basic IPv4 forwarding by parsing custom UDP packets (port 5555) and performing ALU addition on registers.
* `topology/topo.py`: Mininet script to bring up 1 simple_switch and 4 hosts.
* `controller/s1-commands.txt`: Pre-defined routing table rules for S1.
* `p4app.json`: Configuration for running the project via `p4run`.
* `client/worker.py`: Simulates an FL client sending gradient updates (quantized into integer sums).
* `client/server.py`: Simulates the Parameter Server receiving the aggregated weights.

## How to Run (via Docker)

This project has been fully containerized so you don't need any Linux or Python dependencies installed on Windows. 

1. **Build and start the container:**
   Open a PowerShell terminal and run:
   ```bash
   docker-compose up -d --build
   ```

2. **Start the Mininet Topology (Switch + Network):**
   In the same PowerShell terminal, compile the switch and boot the virtual network:
   ```bash
   docker exec -it p4_fl_aggregator_container python3 run_mininet.py
   ```
   *(Wait until it says `mininet> ` and leave this terminal open!)*

3. **Start the Parameter Server (h4):**
   Open a **second** PowerShell terminal and run:
   ```bash
   docker exec -it p4_fl_aggregator_container mx h4 python3 client/server.py
   ```
   *(It will say "Listening for aggregated updates...". Leave it open!)*

4. **Trigger the Federated Learning Workers:**
   To see the switch physically aggregate the numbers, you need to send weights from the workers at the same time. Open **two more** PowerShell terminals.

   In Terminal 3, type (but don't press enter yet!):
   ```bash
   docker exec -it p4_fl_aggregator_container mx h1 python3 client/worker.py --id 1
   ```

   In Terminal 4, type (but don't press enter yet!):
   ```bash
   docker exec -it p4_fl_aggregator_container /bin/bash -c "mx h2 python3 client/worker.py --id 2 & mx h3 python3 client/worker.py --id 3"
   ```

   Now, quickly press **Enter in Terminal 3**, and then **Enter in Terminal 4**! 

5. **The Result:**
   Look at your Server (Terminal 2). You will see it receives precisely **one** mathematically summed packet directly from the physical switch!
