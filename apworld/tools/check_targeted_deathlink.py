#!/usr/bin/env python3
"""Exercise targeted DeathLink routing through the stock 0.6.8 command handler."""

import argparse
import asyncio
import os
import sys
from pathlib import Path
from types import SimpleNamespace


async def check(server):
    sender = SimpleNamespace(auth=True, slot=1, team=0, tags=["DeathLink"])
    target = SimpleNamespace(auth=True, slot=2, team=0, tags=["DeathLink"])
    bystander = SimpleNamespace(auth=True, slot=3, team=0, tags=["DeathLink"])
    other_team = SimpleNamespace(auth=True, slot=2, team=1, tags=["DeathLink"])
    received = []

    async def deliver(client, packet):
        assert packet[0]["cmd"] == "Bounced"
        received.append(client)

    ctx = SimpleNamespace(endpoints=[sender, target, bystander, other_team],
                          dumper=lambda packet: packet, send_encoded_msgs=deliver)
    packet = {"cmd": "Bounce", "operator": "and", "slots": [2], "tags": ["DeathLink"],
              "data": {"time": 12.5, "source": "FTL", "cause": "FTL lost a crew member"}}

    await server.process_client_cmd(ctx, sender, packet.copy())
    assert received == [target], received
    received.clear()

    target.tags = []
    await server.process_client_cmd(ctx, sender, packet.copy())
    assert received == [], received

    ctx.endpoints.remove(target)
    await server.process_client_cmd(ctx, sender, packet.copy())
    assert received == [], received


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", type=Path, help="Archipelago 0.6.8 source checkout")
    args = parser.parse_args()
    source = args.source.resolve()
    os.chdir(source)
    sys.path.insert(0, str(source))

    import ModuleUpdate
    ModuleUpdate.update = lambda *args, **kwargs: None
    import MultiServer
    from Utils import version_tuple

    if tuple(version_tuple) != (0, 6, 8):
        parser.error("the server source must be version 0.6.8")
    asyncio.run(check(MultiServer))
    print("Targeted DeathLink routing passed (target, bystander, team, toggle, disconnect).")


if __name__ == "__main__":
    main()
