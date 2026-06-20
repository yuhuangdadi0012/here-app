import { Body, Controller, Get, Param, ParseUUIDPipe, Post, UseGuards } from '@nestjs/common';
import { CurrentUser } from '../auth/decorators/current-user.decorator';
import { JwtAuthGuard } from '../auth/guards/jwt-auth.guard';
import { SafeUser } from '../users/users.service';
import { CreateReportDto } from './dto/create-report.dto';
import { SafetyService } from './safety.service';

@Controller('safety')
@UseGuards(JwtAuthGuard)
export class SafetyController {
  constructor(private readonly safety: SafetyService) {}

  @Post('reports')
  report(@CurrentUser() user: SafeUser, @Body() dto: CreateReportDto) {
    return this.safety.report(user.id, dto);
  }

  @Get('blocks')
  blocks(@CurrentUser() user: SafeUser) {
    return this.safety.blocks(user.id);
  }

  @Post('blocks/:id')
  block(@CurrentUser() user: SafeUser, @Param('id', ParseUUIDPipe) id: string) {
    return this.safety.toggleBlock(user.id, id);
  }
}
