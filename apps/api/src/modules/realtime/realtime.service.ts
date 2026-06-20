import { Injectable } from '@nestjs/common';
import { JwtService } from '@nestjs/jwt';
import { IncomingMessage, Server } from 'node:http';
import WebSocket, { WebSocketServer } from 'ws';

@Injectable()
export class RealtimeHub {
  private readonly clients = new Map<string, Set<WebSocket>>();

  attach(server: Server, jwt: JwtService) {
    const webSocketServer = new WebSocketServer({ noServer: true });
    server.on('upgrade', async (request, socket, head) => {
      const url = new URL(request.url ?? '/', 'http://localhost');
      if (url.pathname !== '/realtime') return socket.destroy();
      try {
        const token = url.searchParams.get('token');
        if (!token) throw new Error('Missing token');
        const payload = await jwt.verifyAsync<{ sub: string }>(token);
        webSocketServer.handleUpgrade(request, socket, head, (client) => {
          this.connect(payload.sub, client, request);
        });
      } catch {
        socket.write('HTTP/1.1 401 Unauthorized\r\n\r\n');
        socket.destroy();
      }
    });
  }

  broadcast(userIds: string[], event: Record<string, unknown>) {
    const payload = JSON.stringify(event);
    for (const userId of new Set(userIds)) {
      for (const client of this.clients.get(userId) ?? []) {
        if (client.readyState === WebSocket.OPEN) client.send(payload);
      }
    }
  }

  private connect(userId: string, client: WebSocket, _request: IncomingMessage) {
    const clients = this.clients.get(userId) ?? new Set<WebSocket>();
    clients.add(client);
    this.clients.set(userId, clients);
    client.send(JSON.stringify({ type: 'ready' }));
    client.on('close', () => {
      clients.delete(client);
      if (!clients.size) this.clients.delete(userId);
    });
    client.on('error', () => client.close());
  }
}
