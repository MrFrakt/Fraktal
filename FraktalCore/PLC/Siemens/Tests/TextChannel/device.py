"""A device that talks in lines of text over TCP, for the test of FB_TcpTextChannel.

It is an ordinary socket server and shares no code with the PLC. Each line it receives is a
command; the PLC's test program (src/34_F_TextChannelTests.scl) knows the right answers.

    python device.py <address to listen on> [port]
"""
import re
import socket
import struct
import sys
import time

LINE = re.compile(rb'\r\n|\r|\n')


def serve(connection, ended):
    """Answer until the connection ends. Returns True when the PLC ended it."""
    received = b''
    asked = False                   # a connection given up before its first line does not count
    while True:
        try:
            data = connection.recv(4096)
        except ConnectionError:
            data = b''
        if not data:
            return asked
        asked = True
        received += data
        while found := LINE.search(received):
            line, end, received = received[:found.start()].decode('ascii'), found.group(), received[found.end():]
            command, _, text = line.partition(',')
            if command == 'ECHO':
                answer = [text + '\r']
            elif command == 'SPLIT':
                answer = ['SP', 'LI', 'T\r']
            elif command == 'THREE':
                answer = ['one\rtwo\rthree\r']
            elif command == 'ENDS':
                answer = ['cr\rlf\ncrlf\r\n\r\nlast\r']
            elif command == 'LONG':
                answer = ['x' * int(text) + '\r']
            elif command == 'FLOOD':
                answer = [''.join(f'{number}\r' for number in range(1, 501))]
            elif command == 'END':
                answer = [{b'\r': 'CR', b'\n': 'LF', b'\r\n': 'CRLF'}[end] + '\r']
            elif command == 'ENDED':
                answer = [f'{ended}\r']
            elif command == 'DROP':
                return False
            elif command == 'RESET':
                connection.setsockopt(socket.SOL_SOCKET, socket.SO_LINGER, struct.pack('hh', 1, 0))
                return False
            else:
                raise SystemExit(f'unknown command: {line!r}')
            for piece in answer:
                try:
                    connection.sendall(piece.encode('ascii'))
                except ConnectionError:
                    return True
                if len(answer) > 1:
                    time.sleep(0.1)


def main(address, port=4000):
    ended = 0
    with socket.create_server((address, int(port))) as server:
        print(f'listening on {address}:{port}', flush=True)
        while True:
            connection, peer = server.accept()
            with connection:
                connection.setsockopt(socket.IPPROTO_TCP, socket.TCP_NODELAY, 1)
                print('connected', peer[0], flush=True)
                by_plc = serve(connection, ended)
                ended += by_plc
            print('ended by the PLC' if by_plc else 'ended by the device', flush=True)


if __name__ == '__main__':
    main(*sys.argv[1:])
