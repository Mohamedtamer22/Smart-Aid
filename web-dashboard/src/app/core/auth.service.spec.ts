import { TestBed } from '@angular/core/testing';
import { provideHttpClient } from '@angular/common/http';
import { HttpTestingController, provideHttpClientTesting } from '@angular/common/http/testing';
import { AuthService, resolveApiBase } from './auth.service';

describe('resolveApiBase & AuthService', () => {
  const globalObj = globalThis as Record<string, unknown>;

  afterEach(() => {
    delete globalObj['__SMARTAID_API_BASE__'];
    localStorage.clear();
    const meta = document.querySelector('meta[name="smartaid-api-base"]');
    if (meta) meta.setAttribute('content', '');
  });

  it('defaults to http://localhost:8080 when no override is configured', () => {
    delete globalObj['__SMARTAID_API_BASE__'];
    localStorage.clear();
    expect(resolveApiBase()).toBe('http://localhost:8080');
  });

  it('prioritizes window.__SMARTAID_API_BASE__, strips trailing slashes, and ignores invalid URLs', () => {
    globalObj['__SMARTAID_API_BASE__'] = '  https://ecc.smartaid.example/  ';
    expect(resolveApiBase()).toBe('https://ecc.smartaid.example');

    globalObj['__SMARTAID_API_BASE__'] = 'javascript:alert(1)';
    localStorage.setItem('smartaid_api_base', 'http://192.168.1.50:8080///');
    expect(resolveApiBase()).toBe('http://192.168.1.50:8080');
  });

  it('uses <meta name="smartaid-api-base"> before localStorage fallback', () => {
    let meta = document.querySelector('meta[name="smartaid-api-base"]');
    if (!meta) {
      meta = document.createElement('meta');
      meta.setAttribute('name', 'smartaid-api-base');
      document.head.appendChild(meta);
    }
    meta.setAttribute('content', 'https://meta-api.smartaid.local:8443/');
    localStorage.setItem('smartaid_api_base', 'http://10.0.2.2:8080');
    expect(resolveApiBase()).toBe('https://meta-api.smartaid.local:8443');
  });

  it('persists session on login, checks roles, and clears storage on logout', () => {
    TestBed.configureTestingModule({
      providers: [provideHttpClient(), provideHttpClientTesting()],
    });
    const auth = TestBed.inject(AuthService);
    const httpMock = TestBed.inject(HttpTestingController);

    auth.login('demo.ems@smartaid.local', 'secret').subscribe();
    const loginReq = httpMock.expectOne(`${auth.apiBase}/api/auth/login`);
    expect(loginReq.request.method).toBe('POST');
    loginReq.flush({
      accessToken: 'jwt-access',
      refreshToken: 'jwt-refresh',
      tokenType: 'Bearer',
      expiresInSeconds: 3600,
      user: {
        id: 'u-1',
        email: 'demo.ems@smartaid.local',
        displayName: 'EMS Coordinator',
        roles: ['USER', 'EMS'],
      },
    });

    expect(auth.isAuthenticated()).toBe(true);
    expect(auth.hasAnyRole('EMS')).toBe(true);
    expect(auth.hasAnyRole('ADMIN')).toBe(false);

    auth.logout();
    const logoutReq = httpMock.expectOne(`${auth.apiBase}/api/auth/logout`);
    logoutReq.flush({});
    expect(auth.isAuthenticated()).toBe(false);
    httpMock.verify();
  });

  it('survives localStorage SecurityError during login, refreshToken, and logout', () => {
    TestBed.configureTestingModule({
      providers: [provideHttpClient(), provideHttpClientTesting()],
    });
    const auth = TestBed.inject(AuthService);
    const httpMock = TestBed.inject(HttpTestingController);

    const setSpy = vi.spyOn(Storage.prototype, 'setItem').mockImplementation(() => {
      throw new DOMException('Blocked', 'SecurityError');
    });
    const removeSpy = vi.spyOn(Storage.prototype, 'removeItem').mockImplementation(() => {
      throw new DOMException('Blocked', 'SecurityError');
    });

    try {
      expect(() => auth.login('demo.ems@smartaid.local', 'secret').subscribe()).not.toThrow();
      const loginReq = httpMock.expectOne(`${auth.apiBase}/api/auth/login`);
      loginReq.flush({
        accessToken: 'jwt-access-1',
        refreshToken: 'jwt-refresh-1',
        tokenType: 'Bearer',
        expiresInSeconds: 3600,
        user: {
          id: 'u-1',
          email: 'demo.ems@smartaid.local',
          displayName: 'EMS Coordinator',
          roles: ['USER', 'EMS'],
        },
      });
      expect(auth.isAuthenticated()).toBe(true);

      expect(() => auth.refreshToken().subscribe()).not.toThrow();
      const refreshReq = httpMock.expectOne(`${auth.apiBase}/api/auth/refresh`);
      refreshReq.flush({
        accessToken: 'jwt-access-2',
        refreshToken: 'jwt-refresh-2',
        tokenType: 'Bearer',
        expiresInSeconds: 3600,
        user: {
          id: 'u-1',
          email: 'demo.ems@smartaid.local',
          displayName: 'EMS Coordinator',
          roles: ['USER', 'EMS'],
        },
      });
      expect(auth.accessToken()).toBe('jwt-access-2');

      expect(() => auth.logout()).not.toThrow();
      const logoutReq = httpMock.expectOne(`${auth.apiBase}/api/auth/logout`);
      logoutReq.flush({});
      expect(auth.isAuthenticated()).toBe(false);
      httpMock.verify();
    } finally {
      setSpy.mockRestore();
      removeSpy.mockRestore();
    }
  });
});
