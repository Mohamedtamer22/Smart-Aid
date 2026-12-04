import { inject } from '@angular/core';
import { CanActivateFn, Router } from '@angular/router';
import { AppStateService } from '../app-state.service';
import { AuthService } from '../auth.service';
import { defaultRouteForRoles } from '../role-routing';

export function roleGuard(...allowedRoles: string[]): CanActivateFn {
  return (_route, state) => {
    const auth = inject(AuthService);
    const router = inject(Router);
    const appState = inject(AppStateService);

    if (!auth.isAuthenticated()) {
      return router.createUrlTree(['/login'], {
        queryParams: state?.url && state.url !== '/login' ? { redirect: state.url } : undefined,
      });
    }

    if (auth.hasAnyRole(...allowedRoles)) {
      return true;
    }

    appState.notifyAccessDenied();
    return router.createUrlTree([defaultRouteForRoles(auth.roles())]);
  };
}
