import { Params } from '@angular/router';

export function defaultRouteForRoles(roles: readonly string[]): string {
  if (roles.includes('ADMIN')) return '/ecc';
  if (roles.includes('EMS')) return '/portals/ems';
  if (roles.includes('HOSPITAL')) return '/portals/hospital';
  if (roles.includes('DOCTOR')) return '/portals/doctor';
  if (roles.includes('PHARMACIST')) return '/portals/pharmacy';
  if (roles.includes('LAB_STAFF')) return '/portals/laboratory';
  if (roles.includes('BLOOD_BANK_STAFF')) return '/portals/blood-bank';
  if (roles.includes('VOLUNTEER')) return '/volunteer';
  return '/citizen';
}

export interface ResolvedNotificationNavigation {
  commands: string[];
  queryParams?: Params;
}

export function resolveNotificationActionRoute(
  actionRoute: string | null | undefined,
  roles: readonly string[],
): ResolvedNotificationNavigation {
  if (!actionRoute || !actionRoute.trim()) {
    return { commands: ['/notifications'] };
  }

  const trimmed = actionRoute.trim();
  const [rawPath, rawQuery] = trimmed.split('?');
  const path = rawPath.startsWith('/') ? rawPath : `/${rawPath}`;
  const queryParams: Params = {};
  if (rawQuery) {
    const sp = new URLSearchParams(rawQuery);
    sp.forEach((v, k) => {
      queryParams[k] = v;
    });
  }

  if (path === '/ecc' || path === '/overview') {
    return {
      commands: [roles.includes('EMS') && !roles.includes('ADMIN') ? '/portals/ems' : '/ecc'],
      queryParams: Object.keys(queryParams).length ? queryParams : undefined,
    };
  }

  if (
    path === '/portals/ems' ||
    path === '/portals/hospital' ||
    path === '/portals/doctor' ||
    path === '/portals/pharmacy' ||
    path === '/portals/laboratory' ||
    path === '/portals/blood-bank' ||
    path === '/disaster' ||
    path === '/map' ||
    path === '/admin' ||
    path === '/analytics' ||
    path === '/citizen' ||
    path === '/volunteer' ||
    path === '/notifications'
  ) {
    return {
      commands: [path],
      queryParams: Object.keys(queryParams).length ? queryParams : undefined,
    };
  }

  if (path.startsWith('/volunteer')) {
    return {
      commands: ['/volunteer'],
      queryParams: Object.keys(queryParams).length ? queryParams : undefined,
    };
  }

  if (path.startsWith('/emergencies/')) {
    const incidentId = path.slice('/emergencies/'.length).split('/')[0];
    const merged = { ...queryParams, ...(incidentId ? { incident: incidentId } : {}) };
    if (roles.includes('ADMIN')) {
      return { commands: ['/ecc'], queryParams: merged };
    }
    if (roles.includes('EMS')) {
      return { commands: ['/portals/ems'], queryParams: merged };
    }
    if (roles.includes('DOCTOR')) {
      return { commands: ['/portals/doctor'], queryParams: merged };
    }
    if (roles.includes('HOSPITAL')) {
      return { commands: ['/portals/hospital'], queryParams: merged };
    }
    if (roles.includes('VOLUNTEER')) {
      return { commands: ['/volunteer'], queryParams: merged };
    }
    return { commands: ['/citizen'], queryParams: merged };
  }

  if (path.startsWith('/healthcare/')) {
    const segments = path.split('/').filter(Boolean);
    const domain = segments[1] ?? '';
    const resourceId = segments[3] ?? segments[2] ?? '';
    const merged: Params = {
      ...queryParams,
      ...(domain ? { section: domain } : {}),
      ...(resourceId ? { id: resourceId } : {}),
    };
    return { commands: ['/citizen'], queryParams: merged };
  }

  return { commands: [defaultRouteForRoles(roles)] };
}
