# NestJS Security Fixes — Quick Reference

Use this reference when applying security fixes to NestJS backend projects.

---

## 1. Helmet (Security Headers)

```bash
npm install helmet
```

```typescript
// main.ts
import helmet from 'helmet';

async function bootstrap() {
  const app = await NestFactory.create(AppModule);
  app.use(helmet()); // SECURITY-FIX: adds security headers
  await app.listen(3000);
}
```

---

## 2. Rate Limiting

```bash
npm install @nestjs/throttler
```

```typescript
// app.module.ts
import { ThrottlerModule, ThrottlerGuard } from '@nestjs/throttler';
import { APP_GUARD } from '@nestjs/core';

@Module({
  imports: [
    ThrottlerModule.forRoot([{
      ttl: 60000,    // 1 minute window
      limit: 100,    // max 100 requests per window
    }]),
  ],
  providers: [
    { provide: APP_GUARD, useClass: ThrottlerGuard }, // SECURITY-FIX: global rate limit
  ],
})
export class AppModule {}
```

---

## 3. CORS with Allowlist

```typescript
// main.ts
async function bootstrap() {
  const app = await NestFactory.create(AppModule);

  // SECURITY-FIX: CORS restricted to allowed origins
  const allowedOrigins = process.env.ALLOWED_ORIGINS?.split(',') || [];
  app.enableCors({
    origin: (origin, callback) => {
      if (!origin || allowedOrigins.includes(origin)) {
        callback(null, true);
      } else {
        callback(new Error('CORS not allowed'));
      }
    },
    credentials: true,
    methods: ['GET', 'POST', 'PUT', 'PATCH', 'DELETE'],
  });

  await app.listen(3000);
}
```

---

## 4. JWT with Expiry

```typescript
// auth.service.ts
@Injectable()
export class AuthService {
  constructor(private jwtService: JwtService) {}

  async generateToken(payload: JwtPayload): Promise<string> {
    return this.jwtService.sign(payload, {
      expiresIn: process.env.JWT_EXPIRY || '1h', // SECURITY-FIX: token expires
      secret: process.env.JWT_SECRET,
    });
  }
}
```

---

## 5. Secure Cookie Configuration

```typescript
// SECURITY-FIX: secure cookie flags
response.cookie('session', token, {
  httpOnly: true,       // not accessible via JavaScript
  secure: true,         // only sent over HTTPS
  sameSite: 'strict',   // prevents CSRF
  maxAge: 3600000,      // 1 hour
  path: '/',
});
```

---

## 6. Input Validation (Global Pipe)

```typescript
// main.ts
import { ValidationPipe } from '@nestjs/common';

async function bootstrap() {
  const app = await NestFactory.create(AppModule);

  // SECURITY-FIX: global input validation
  app.useGlobalPipes(new ValidationPipe({
    whitelist: true,           // strip unknown properties
    forbidNonWhitelisted: true, // throw on unknown properties
    transform: true,            // auto-transform types
  }));

  await app.listen(3000);
}
```

---

## 7. Error Response Sanitization

```typescript
// http-exception.filter.ts
import { ExceptionFilter, Catch, ArgumentsHost, HttpException, HttpStatus } from '@nestjs/common';

@Catch()
export class AllExceptionsFilter implements ExceptionFilter {
  catch(exception: unknown, host: ArgumentsHost) {
    const ctx = host.switchToHttp();
    const response = ctx.getResponse();

    const status = exception instanceof HttpException
      ? exception.getStatus()
      : HttpStatus.INTERNAL_SERVER_ERROR;

    // SECURITY-FIX: never expose stack traces or internal errors
    const message = exception instanceof HttpException
      ? exception.getResponse()
      : { message: 'Internal server error' }; // generic message

    if (process.env.NODE_ENV !== 'development') {
      // Log full error internally
      console.error('Unhandled exception:', exception);
    }

    response.status(status).json({
      statusCode: status,
      message: typeof message === 'string' ? message : (message as any).message,
      timestamp: new Date().toISOString(),
    });
  }
}
```

---

## 8. SQL Injection Prevention (Prisma)

```typescript
// ❌ INSECURE: string concatenation in raw query
const users = await prisma.$queryRawUnsafe(
  `SELECT * FROM users WHERE name = '${userInput}'`
);

// ✅ SECURE: parameterized query
const users = await prisma.$queryRaw`
  SELECT * FROM users WHERE name = ${userInput}
`;

// ✅ BEST: use Prisma Client methods (always parameterized)
const users = await prisma.user.findMany({
  where: { name: userInput },
});
```

---

## 9. Path Traversal Prevention

```typescript
import * as path from 'path';

// SECURITY-FIX: validate file path is within allowed directory
function safeFilePath(userInput: string, baseDir: string): string {
  const resolved = path.resolve(baseDir, userInput);
  if (!resolved.startsWith(path.resolve(baseDir))) {
    throw new ForbiddenException('Path traversal detected');
  }
  return resolved;
}
```

---

## 10. SSRF Prevention

```typescript
import { URL } from 'url';

// SECURITY-FIX: validate URL against allowlist
const ALLOWED_HOSTS = ['api.befly.com.br', 'cdn.befly.com.br'];

function validateUrl(urlString: string): URL {
  const url = new URL(urlString);

  if (!ALLOWED_HOSTS.includes(url.hostname)) {
    throw new ForbiddenException(`Host ${url.hostname} not allowed`);
  }

  if (!['https:'].includes(url.protocol)) {
    throw new ForbiddenException('Only HTTPS allowed');
  }

  // Block internal IPs
  const blockedPatterns = ['127.', '10.', '172.16.', '192.168.', '169.254.', '0.'];
  if (blockedPatterns.some(p => url.hostname.startsWith(p))) {
    throw new ForbiddenException('Internal addresses not allowed');
  }

  return url;
}
```
