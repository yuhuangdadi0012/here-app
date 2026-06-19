import { IsEmail, IsString, MaxLength, MinLength } from 'class-validator';

export class RegisterDto {
  @IsEmail()
  email!: string;

  @IsString()
  @MinLength(2)
  @MaxLength(30)
  nickname!: string;

  @IsString()
  @MinLength(6)
  password!: string;
}

