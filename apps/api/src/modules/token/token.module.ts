import { Global, Module } from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { JwtModule } from '@nestjs/jwt';

@Global()
@Module({
  imports: [
    JwtModule.registerAsync({
      inject: [ConfigService],
      useFactory: (configService: ConfigService) => {
        const secret = configService.get<string>('JWT_ACCESS_SECRET');
        if (configService.get('NODE_ENV') === 'production' && (!secret || secret.length < 32 || secret.startsWith('replace-me'))) {
          throw new Error('JWT_ACCESS_SECRET must contain at least 32 characters in production');
        }
        return { secret: secret || 'dev-access-secret', signOptions: { expiresIn: '7d' } };
      }
    })
  ],
  exports: [JwtModule]
})
export class TokenModule {}

