# Lossy-link simulator for tools/net_jitter_probe.gd (no tc netem needed).
# UDP proxy: listen 7800 -> 127.0.0.1:7799, delay 150ms +-40ms jitter, 5% loss each direction.
# Other numbers: netsim_proxy.py <listen> <server port> <delay ms> <jitter ms> <loss 0..1> (#617).
import socket,select,random,sys,time,heapq
A=[float(a) for a in sys.argv[1:]]+[7800,7799,150,40,0.05][len(sys.argv)-1:]
L=socket.socket(socket.AF_INET,socket.SOCK_DGRAM);L.bind(("127.0.0.1",int(A[0])));L.setblocking(False)
up={};back={};q=[];n=0
def sched(sock,data,addr):
    global n
    if random.random()<A[4]: return
    n+=1;heapq.heappush(q,(time.time()+max(0,random.gauss(A[2]/1e3,A[3]/1e3)),n,sock,data,addr))
while True:
    socks=[L]+list(up.values())
    t=0.002
    r,_,_=select.select(socks,[],[],t)
    for s in r:
        data,addr=s.recvfrom(65535)
        if s is L:
            if addr not in up:
                u=socket.socket(socket.AF_INET,socket.SOCK_DGRAM);u.bind(("127.0.0.1",0));u.setblocking(False);up[addr]=u;back[u]=addr
            sched(up[addr],data,("127.0.0.1",int(A[1])))
        else: sched(L,data,back[s])
    now=time.time()
    while q and q[0][0]<=now:
        _,_,s,d,a=heapq.heappop(q); s.sendto(d,a)
