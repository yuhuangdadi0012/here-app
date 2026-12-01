import { CanActivate, ExecutionContext, Injectable, UnauthorizedException } from '@nestjs/common';
import { JwtService } from '@nestjs/jwt';
import { UsersService } from '../../users/users.service';

@Injectable()
export class OptionalJwtAuthGuard implements CanActivate {
  constructor(private readonly jwt: JwtService, private readonly users: UsersService) {}

  async canActivate(context: ExecutionContext) {
    const request = context.switchToHttp().getRequest();
    const header = request.headers.authorization as string | undefined;
    if (!header) return true;
    if (!header.startsWith('Bearer ')) throw new UnauthorizedException('Invalid authorization header');
    try {
      const payload = await this.jwt.verifyAsync<{ sub: string }>(header.slice(7).trim());
      if (typeof payload.sub !== 'string') return true;
      const user = await this.users.findById(payload.sub);
      if (!user || user.status !== 'active') throw new Error('Inactive user');
      request.user = this.users.toSafeUser(user);
      return true;
    } catch {
      throw new UnauthorizedException('Invalid or expired token');
    }
  }
}
