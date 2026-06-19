import { Module } from '@nestjs/common';
import { ConfigModule } from '@nestjs/config';
import { AuthModule } from './auth/auth.module';
import { HealthController } from './health/health.controller';
import { MessagesModule } from './messages/messages.module';
import { PlacesModule } from './places/places.module';
import { PostsModule } from './posts/posts.module';
import { PrismaModule } from './prisma/prisma.module';
import { TokenModule } from './token/token.module';
import { UsersModule } from './users/users.module';

@Module({
  imports: [
    ConfigModule.forRoot({
      isGlobal: true
    }),
    PrismaModule,
    TokenModule,
    AuthModule,
    UsersModule,
    PlacesModule,
    PostsModule,
    MessagesModule
  ],
  controllers: [HealthController]
})
export class AppModule {}
