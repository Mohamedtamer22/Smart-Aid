export function safeRoles(roles: unknown): string[] {
  return Array.isArray(roles) ? roles.map((r) => String(r)) : [];
}

export function formatCoords(loc: unknown): string {
  const obj = loc as Record<string, unknown> | null | undefined;
  if (!obj) return '—';
  const lat = Number(obj['latitude'] ?? 0).toFixed(4);
  const lng = Number(obj['longitude'] ?? 0).toFixed(4);
  return `${lat}, ${lng}`;
}

export function formatTime(ts: unknown): string {
  if (!ts) return '—';
  const raw = String(ts);
  const parsed = new Date(raw);
  if (Number.isNaN(parsed.getTime())) return raw;
  return parsed.toLocaleString(undefined, {
    month: 'short',
    day: '2-digit',
    hour: '2-digit',
    minute: '2-digit',
  });
}

export function priorityClass(priority: unknown): string {
  const p = String(priority ?? '').toUpperCase();
  if (p === 'CRITICAL' || p === 'EMERGENCY' || p === 'STAT' || p === 'RED') return 'badge-critical';
  if (p === 'HIGH' || p === 'URGENT' || p === 'YELLOW') return 'badge-high';
  return 'badge-standard';
}

export function statusClass(status: unknown): string {
  const s = String(status ?? '').toUpperCase();
  if (
    s === 'RESOLVED' ||
    s === 'COMPLETED' ||
    s === 'FULFILLED' ||
    s === 'DELIVERED' ||
    s === 'VERIFIED' ||
    s === 'ACTIVE' ||
    s === 'AVAILABLE' ||
    s === 'CONFIRMED' ||
    s === 'APPROVED' ||
    s === 'APPROVED_STOCKED' ||
    s === 'GREEN'
  ) {
    return 'status-success';
  }
  if (
    s === 'EMS_ASSIGNED' ||
    s === 'RESPONDER_ASSIGNED' ||
    s === 'AMBULANCE_ASSIGNED' ||
    s === 'DISPATCHED' ||
    s === 'IN_TRANSIT' ||
    s === 'EN_ROUTE' ||
    s === 'HOSPITAL_SELECTED' ||
    s === 'ALLOCATED' ||
    s === 'SAMPLE_COLLECTED' ||
    s === 'IN_PROGRESS' ||
    s === 'PICKED_UP' ||
    s === 'DISPENSED'
  ) {
    return 'status-info';
  }
  if (
    s === 'SEARCHING' ||
    s === 'PENDING' ||
    s === 'SCHEDULED' ||
    s === 'NEW' ||
    s === 'RX_PENDING' ||
    s === 'UNDER_REVIEW' ||
    s === 'INSPECTION_SCHEDULED' ||
    s === 'PARTIAL' ||
    s === 'OFFERED' ||
    s === 'SCREENING_PENDING' ||
    s === 'YELLOW'
  ) {
    return 'status-warning';
  }
  if (
    s === 'CANCELLED' ||
    s === 'DISABLED' ||
    s === 'CRITICAL' ||
    s === 'REJECTED' ||
    s === 'EXPIRED_BLOCKED' ||
    s === 'FAILED' ||
    s === 'DEFERRED' ||
    s === 'RED' ||
    s === 'BLACK'
  ) {
    return 'status-critical';
  }
  return 'status-muted';
}

export function congestionClass(val: number | null | undefined): string {
  const n = val === null || val === undefined ? 35 : Number(val);
  if (Number.isNaN(n)) return 'bar-green';
  if (n >= 75) return 'bar-red';
  if (n >= 45) return 'bar-amber';
  return 'bar-green';
}

export function bloodLevelPercent(units: unknown): number {
  const n = Number(units ?? 0);
  if (Number.isNaN(n) || n <= 0) return 0;
  return Math.min(100, Math.round((n / 20) * 100));
}

export function bloodLevelClass(units: unknown): string {
  const n = Number(units ?? 0);
  if (n <= 4) return 'blood-critical';
  if (n <= 9) return 'blood-low';
  return 'blood-healthy';
}

export function asPercent(val: unknown): number {
  const n = Number(val ?? 0);
  if (Number.isNaN(n)) return 0;
  return Math.max(0, Math.min(100, n));
}

export function triggerBlobDownload(blob: Blob, filename: string): void {
  if (typeof window === 'undefined' || typeof document === 'undefined' || typeof URL.createObjectURL !== 'function') {
    return;
  }
  const objectUrl = URL.createObjectURL(blob);
  const link = document.createElement('a');
  link.href = objectUrl;
  link.download = filename;
  link.style.display = 'none';
  document.body.appendChild(link);
  link.click();
  document.body.removeChild(link);
  setTimeout(() => URL.revokeObjectURL(objectUrl), 1000);
}
