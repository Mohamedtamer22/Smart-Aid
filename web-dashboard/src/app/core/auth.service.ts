import { Injectable, signal, computed } from '@angular/core';
import { HttpClient } from '@angular/common/http';
import { tap } from 'rxjs/operators';
import { throwError } from 'rxjs';

export interface AuthUser {
  id: string;
  email: string;
  displayName: string;
  roles: string[];
}

export interface TokenResponse {
  accessToken: string;
  refreshToken: string;
  tokenType: string;
  expiresInSeconds: number;
  user: AuthUser;
}

function defaultApiBase(): string {
  if (typeof window !== 'undefined' && window.location?.hostname) {
    return `${window.location.protocol === 'https:' ? 'https:' : 'http:'}//${window.location.hostname}:8080`;
  }
  return 'http://localhost:8080';
}
const HTTP_URL_PATTERN = /^https?:\/\/[^\s/$.?#].[^\s]*$/i;

function normalizeApiBaseCandidate(raw: unknown): string | null {
  if (typeof raw !== 'string') return null;
  const trimmed = raw.trim().replace(/\/+$/, '');
  if (!trimmed || !HTTP_URL_PATTERN.test(trimmed)) return null;
  return trimmed;
}

export function resolveApiBase(): string {
  const globalCandidate = normalizeApiBaseCandidate(
    (globalThis as Record<string, unknown>)['__SMARTAID_API_BASE__'],
  );
  if (globalCandidate) return globalCandidate;

  if (typeof document !== 'undefined') {
    const metaEl = document.querySelector('meta[name="smartaid-api-base"]');
    const metaCandidate = normalizeApiBaseCandidate(metaEl?.getAttribute('content'));
    if (metaCandidate) return metaCandidate;
  }

  try {
    if (typeof localStorage !== 'undefined') {
      const storageCandidate = normalizeApiBaseCandidate(localStorage.getItem('smartaid_api_base'));
      if (storageCandidate) return storageCandidate;
    }
  } catch {
    // Ignore storage access errors in restricted browser contexts.
  }

  return defaultApiBase();
}

@Injectable({ providedIn: 'root' })
export class AuthService {
  readonly apiBase = resolveApiBase();
  private readonly storageKey = 'smartaid_ecc_session_v1';

  readonly session = signal<TokenResponse | null>(this.loadStoredSession());
  readonly isAuthenticated = computed(() => this.session() !== null);
  readonly currentUser = computed(() => this.session()?.user ?? null);
  readonly roles = computed(() => this.session()?.user.roles ?? []);

  constructor(private readonly http: HttpClient) {}

  login(email: string, password: string) {
    return this.http
      .post<TokenResponse>(`${this.apiBase}/api/auth/login`, { email, password })
      .pipe(
        tap((res) => {
          this.session.set(res);
          this.safeSetStorage(this.storageKey, JSON.stringify(res));
        }),
      );
  }

  refreshToken() {
    const current = this.session();
    if (!current?.refreshToken) {
      return throwError(() => new Error('No refresh token available'));
    }
    return this.http
      .post<TokenResponse>(`${this.apiBase}/api/auth/refresh`, {
        refreshToken: current.refreshToken,
      })
      .pipe(
        tap((res) => {
          this.session.set(res);
          this.safeSetStorage(this.storageKey, JSON.stringify(res));
        }),
      );
  }

  logout(): void {
    const refreshToken = this.session()?.refreshToken;
    if (refreshToken) {
      this.http
        .post(`${this.apiBase}/api/auth/logout`, { refreshToken })
        .subscribe({ error: () => {} });
    }
    this.session.set(null);
    this.safeRemoveStorage(this.storageKey);
  }

  accessToken(): string | null {
    return this.session()?.accessToken ?? null;
  }

  hasAnyRole(...required: string[]): boolean {
    const userRoles = this.roles();
    return required.some((r) => userRoles.includes(r));
  }

  private loadStoredSession(): TokenResponse | null {
    try {
      const raw = localStorage.getItem(this.storageKey);
      return raw ? (JSON.parse(raw) as TokenResponse) : null;
    } catch {
      return null;
    }
  }

  private safeSetStorage(key: string, value: string): void {
    try {
      if (typeof localStorage !== 'undefined') {
        localStorage.setItem(key, value);
      }
    } catch {
      // Ignore storage SecurityError / QuotaExceededError in restricted browser contexts.
    }
  }

  private safeRemoveStorage(key: string): void {
    try {
      if (typeof localStorage !== 'undefined') {
        localStorage.removeItem(key);
      }
    } catch {
      // Ignore storage SecurityError in restricted browser contexts.
    }
  }
}
