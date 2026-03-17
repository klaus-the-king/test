import asyncio
from fastapi import FastAPI, WebSocket, WebSocketDisconnect
from fastapi.staticfiles import StaticFiles
from simulation import VillageSimulation

app = FastAPI(title="AI Village Simulation")
sim = VillageSimulation()
clients: list[WebSocket] = []


@app.on_event("startup")
async def startup():
    sim.initialize()
    asyncio.create_task(simulation_loop())


async def simulation_loop():
    """One agent thinks every 10 seconds."""
    while True:
        await asyncio.sleep(10)
        try:
            state = await sim.step()
            await broadcast(state)
        except Exception as e:
            print(f"[SIM ERROR] {e}")


async def broadcast(data: dict):
    dead = []
    for ws in clients:
        try:
            await ws.send_json(data)
        except Exception:
            dead.append(ws)
    for ws in dead:
        if ws in clients:
            clients.remove(ws)


@app.websocket("/ws")
async def ws_endpoint(websocket: WebSocket):
    await websocket.accept()
    clients.append(websocket)
    # Send current state immediately
    await websocket.send_json(sim.get_state())
    try:
        while True:
            data = await websocket.receive_json()
            if data.get("type") == "world_event":
                msg = data.get("message", "").strip()
                if msg:
                    sim.add_world_event(msg)
                    await broadcast(sim.get_state())
    except WebSocketDisconnect:
        pass
    except Exception as e:
        print(f"[WS ERROR] {e}")
    finally:
        if websocket in clients:
            clients.remove(websocket)


app.mount("/", StaticFiles(directory="static", html=True), name="static")
