import { HttpErrorResponse, HttpInterceptorFn } from '@angular/common/http';
import { Injectable, inject } from '@angular/core';
import { Router } from '@angular/router';
import { Observable, catchError, finalize, shareReplay, switchMap, tap, throwError } from 'rxjs';
import { AppStateService } from './app-state.service';
import { AuthService, TokenResponse } from './auth.service';
import { isNetworkError } from './ecc.models';

@Injectable({ providedIn: 'root' })
export class AuthRefreshCoordinator {
  private inFlight$: Observable<TokenResponse> | null = null;

  refresh(auth: AuthService): Observable<TokenResponse> {
    if (!this.inFlight$) {
      this.inFlight$ = auth.refreshToken().pipe(
        shareReplay({ bufferSize: 1, refCount: true }),
        finalize(() => {
          this.inFlight$ = null;
        }),
      );
    }
    return this.inFlight$;
  }
}

function isInvalidRefreshError(err: unknown): boolean {
  if (!(err instanceof HttpErrorResponse)) {
    const msg = (err as { message?: string } | null)?.message ?? '';
    return msg.includes('No refresh token');
  }
  if (err.status === 401 || err.status === 403) {
    return true;
  }
  if (err.status === 400) {
    const code = String((err.error as { code?: string } | null)?.code ?? '').toUpperCase();
    return (
      code.includes('INVALID_REFRESH_TOKEN') ||
      code.includes('REFRESH_TOKEN') ||
      code.includes('EXPIRED') ||
      code.includes('REVOKED')
    );
  }
  return false;
}

export const authInterceptor: HttpInterceptorFn = (req, next) => {
  const auth = inject(AuthService);
  const appState = inject(AppStateService);
  const router = inject(Router);
  const coordinator = inject(AuthRefreshCoordinator);

  const token = auth.accessToken();

  const isAuthEndpoint =
    req.url.includes('/api/auth/login') ||
    req.url.includes('/api/auth/refresh') ||
    req.url.includes('/api/auth/logout') ||
    req.url.includes('/api/auth/register');

  const cloned =
    token && !isAuthEndpoint
      ? req.clone({
          setHeaders: {
            Authorization: `Bearer ${token}`,
          },
        })
      : req;

  return next(cloned).pipe(
    tap(() => {
      appState.markBackendOnline();
    }),
    catchError((err: unknown) => {
      if (isNetworkError(err)) {
        appState.markBackendOffline(auth.apiBase);
        return throwError(() => err);
      }

      if (err instanceof HttpErrorResponse && err.status === 401 && !isAuthEndpoint) {
        if (!auth.session()?.refreshToken) {
          auth.logout();
          appState.resetSessionState();
          appState.notifySessionExpired();
          void router.navigate(['/login']);
          return throwError(() => err);
        }

        return coordinator.refresh(auth).pipe(
          switchMap((newRes) => {
            appState.markBackendOnline();
            const retryReq = req.clone({
              setHeaders: {
                Authorization: `Bearer ${newRes.accessToken}`,
              },
            });
            return next(retryReq);
          }),
          catchError((refreshErr: unknown) => {
            if (isNetworkError(refreshErr)) {
              // AGENTS.md Rule #2: Preserve session and surface explicit offline banner on 0/502/504.
              appState.markBackendOffline(auth.apiBase);
              return throwError(() => refreshErr);
            }
            if (isInvalidRefreshError(refreshErr)) {
              auth.logout();
              appState.resetSessionState();
              appState.notifySessionExpired();
              void router.navigate(['/login']);
            } else {
              appState.handleHttpError(refreshErr, 'Authentication refresh error.', auth.apiBase);
            }
            return throwError(() => refreshErr);
          }),
        );
      }
      return throwError(() => err);
    }),
  );
};
