import { NestFactory } from '@nestjs/core';
import { AppModule } from './modules/app.module';
import { ValidationPipe } from '@nestjs/common';
import { NestExpressApplication } from '@nestjs/platform-express';
import { resolve } from 'node:path';
import { JwtService } from '@nestjs/jwt';
import { RealtimeHub } from './modules/realtime/realtime.service';

async function bootstrap() {
  const app = await NestFactory.create<NestExpressApplication>(AppModule);
  app.setGlobalPrefix('api');
  const allowedOrigins = (process.env.CORS_ORIGINS ?? 'http://localhost:3000,http://127.0.0.1:3000')
    .split(',')
    .map((origin) => origin.trim())
    .filter(Boolean);
  app.enableCors({ origin: allowedOrigins });
  const uploadRoot = process.env.UPLOAD_DIR ?? resolve(__dirname, '../../../uploads');
  for (const folder of ['avatars', 'messages']) {
    app.useStaticAssets(resolve(uploadRoot, folder), { prefix: `/uploads/${folder}/` });
  }
  app.useGlobalPipes(
    new ValidationPipe({
      whitelist: true,
      transform: true,
      forbidNonWhitelisted: true
    })
  );
  await app.listen(process.env.PORT ? Number(process.env.PORT) : 3001);
  app.get(RealtimeHub).attach(app.getHttpServer(), app.get(JwtService));
}

bootstrap();
