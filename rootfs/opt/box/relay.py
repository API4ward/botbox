#!/usr/bin/python3 -I
"""Forwards a port of a project to the host for "./box port". Two halves meet at a socket in the project's volume.

In the project, init starts one half as nobody. It connects each visitor to the project's own 127.0.0.1 or ::1.
The other half is a small container for each port, because Docker can publish a port only when it creates a container.
It says which port it is for, so the project needs no restart. The project's firewall stays closed, and dev cannot open the folder.
"""
import asyncio, os, sys
from contextlib import suppress

PORT = os.environ.get("RELAY_PORT")      # only set in the container for the port
SOCKET = "/relay/socket" if PORT else "/home/.relay/socket"


async def copy(reader, writer):
    while data := await reader.read(65536):
        writer.write(data)
        await writer.drain()
    writer.write_eof()                   # the other direction may go on


async def join(reader, writer, connect):
    other = None
    try:
        there, other = await connect(reader, writer)
        await asyncio.gather(copy(reader, other), copy(there, writer))
    except (OSError, EOFError):
        pass                             # nobody listens, or one side is gone
    finally:
        for w in filter(None, (writer, other)):
            w.close()


async def to_project(reader, writer):
    peer, gate = writer.get_extra_info("peername")[0], os.environ["GATEWAY"]
    # As in firewall: the host, or if it listens on more than 127.0.0.1 everybody but the neighbours.
    if peer != gate and (os.environ["LISTEN"].startswith("127.") or peer.rsplit(".", 1)[0] == gate.rsplit(".", 1)[0]):
        raise ConnectionRefusedError
    there = await asyncio.open_unix_connection(SOCKET)
    there[1].write(int(PORT).to_bytes(2, "big"))
    return there


async def to_service(reader, writer):
    port = int.from_bytes(await reader.readexactly(2), "big")
    with suppress(OSError):
        return await asyncio.open_connection("127.0.0.1", port)
    return await asyncio.open_connection("::1", port)


async def main():
    if os.path.exists("/relay/.no-disk"):
        sys.exit("box: the disk of the project is not mounted yet, trying again")      # Docker starts us again, see disk
    if PORT:
        server = await asyncio.start_server(lambda r, w: join(r, w, to_project), "0.0.0.0", 8080)
    else:
        server = await asyncio.start_unix_server(lambda r, w: join(r, w, to_service), SOCKET)
    await server.serve_forever()


asyncio.run(main())
