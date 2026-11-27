import socket, sys, time

def martians():
    total = 0
    with open('/proc/net/stat/rt_cache') as f:
        header = f.readline().split()
        idx = header.index('in_martian_src')
        for line in f:
            total += int(line.split()[idx], 16)
    return total

dst, dport, sport = sys.argv[1], int(sys.argv[2]), int(sys.argv[3])
transparent = sys.argv[4] == 'transparent'
before = martians()
s = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
s.settimeout(3.0)
if transparent:
    s.setsockopt(socket.IPPROTO_IP, 19, 1)          # IP_TRANSPARENT
    s.setsockopt(socket.SOL_SOCKET, 36, 0x80b00)    # SO_MARK, Envoy's SYN mark
else:
    s.setsockopt(socket.SOL_SOCKET, 36, 0x80b00)
s.bind(('', sport))
result = 'connected'
try:
    s.connect((dst, dport))
except Exception as e:
    result = 'timeout' if isinstance(e, socket.timeout) else type(e).__name__
finally:
    s.close()
time.sleep(0.3)
after = martians()
print(f'RESULT={result} DELTA={after - before} transparent={transparent}')
