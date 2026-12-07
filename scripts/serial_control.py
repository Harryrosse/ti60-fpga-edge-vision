"""115200 8N1 command sender. Requires pyserial (Efinity's Python includes it)."""
import argparse
import time
import serial
from serial.tools import list_ports

p=argparse.ArgumentParser(description=__doc__)
p.add_argument('--port',help='e.g. COM5; omit to list ports')
p.add_argument('--command',help='0..6,+,-,m,f,t,r; omit for interactive input')
a=p.parse_args()
if not a.port:
    for port in list_ports.comports(): print(port.device,port.description)
else:
    with serial.Serial(a.port,115200,timeout=0.5) as s:
        time.sleep(0.1)
        def send(cmd):
            for ch in cmd:
                if ch not in '01234567+-mMfFtTrR': raise ValueError('Unknown command: '+ch)
                s.write(ch.encode('ascii'));s.flush()
                echo=s.read(1)
                print(ch, 'echo OK' if echo==ch.encode('ascii') else 'NO ECHO: check port/baud/cable')
                time.sleep(0.05)
        if a.command: send(a.command)
        else:
            print('0 split,1 edge,2 overlay,3 Canny ROI,4 RGB,5 gray,6 median,7 shape recognition; +/- threshold,m median,f freeze,t test,r reset; q quit')
            while True:
                command=input('command> ').strip()
                if command.lower()=='q': break
                send(command)
