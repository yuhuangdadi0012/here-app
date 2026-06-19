import { Controller, Get } from '@nestjs/common';

@Controller('health')
export class HealthController {
  @Get()
  getHealth() {
    return {
      name: 'Here API',
      status: 'ok',
      region: 'CN',
      client: 'ios-first'
    };
  }
}

