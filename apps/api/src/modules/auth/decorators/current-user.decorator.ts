import { createParamDecorator, ExecutionContext } from '@nestjs/common';
import { SafeUser } from '../../users/users.service';

export const CurrentUser = createParamDecorator(
  (_data: unknown, context: ExecutionContext): SafeUser => {
    const request = context.switchToHttp().getRequest();
    return request.user as SafeUser;
  }
);

