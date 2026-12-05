import {
  Component,
  EventEmitter,
  Input,
  OnChanges,
  Output,
  SimpleChanges,
} from '@angular/core';
import { CommonModule } from '@angular/common';
import { FormsModule } from '@angular/forms';
import {
  AppLang,
  DispatchRecommendation,
  EmsIncidentDetail,
  IncidentResponderSummary,
  MapResponderMarker,
  ResponderAssignmentItem,
} from '../../core/ecc.models';
import { ECC_I18N, EccStrings } from '../../core/i18n';

export interface ResponderCandidateView {
  responderId: string;
  displayName: string;
  score: number;
  etaMinutes: number;
  matchingSkills: string[];
  reasons: string[];
  alreadyOnIncident: boolean;
  busyElsewhere: boolean;
  activeMissionId: string | null;
}

interface DraftTaskConfig {
  taskPreset: string;
  customTaskType: string;
  taskNotes: string;
}

const DEFAULT_TASK_SLOTS = ['PRIMARY_RESPONSE', 'TRIAGE_CPR_SUPPORT', 'AED_CROWD_CONTROL'] as const;

@Component({
  selector: 'app-responder-dispatch-panel',
  standalone: true,
  imports: [CommonModule, FormsModule],
  templateUrl: './responder-dispatch-panel.component.html',
  styleUrl: './responder-dispatch-panel.component.css',
})
export class ResponderDispatchPanelComponent implements OnChanges {
  @Input() incidentId: string | null = null;
  @Input() incidentSummary: { emergencyType?: string; priority?: string; status?: string } | null =
    null;
  @Input() detail: EmsIncidentDetail | null = null;
  @Input() recommendations: DispatchRecommendation[] = [];
  @Input() responderDirectory: MapResponderMarker[] = [];
  @Input() adminVolunteers: Array<Record<string, unknown>> = [];
  @Input() loading = false;
  @Input() submitting = false;
  @Input() errorMessage: string | null = null;
  @Input() lang: AppLang = 'en';

  @Output() closePanel = new EventEmitter<void>();
  @Output() refreshDetail = new EventEmitter<string>();
  @Output() submitResponders = new EventEmitter<{
    incidentId: string;
    responders: ResponderAssignmentItem[];
  }>();

  selectedIds: string[] = [];
  draftTasks: Record<string, DraftTaskConfig> = {};

  get t(): EccStrings {
    return ECC_I18N[this.lang];
  }

  ngOnChanges(changes: SimpleChanges): void {
    if (changes['incidentId']) {
      this.selectedIds = [];
      this.draftTasks = {};
    } else if (changes['detail']) {
      const existing = new Set(this.existingResponders.map((r) => r.volunteerId));
      this.selectedIds = this.selectedIds
        .filter((id) => !existing.has(id))
        .slice(0, this.remainingSlots);
    }
  }

  get existingResponders(): IncidentResponderSummary[] {
    return this.detail?.responders ?? [];
  }

  get activeResponderCount(): number {
    return this.existingResponders.filter(
      (r) => r.status === 'ACCEPTED' || r.status === 'ARRIVED',
    ).length;
  }

  get remainingSlots(): number {
    return Math.max(0, 3 - this.activeResponderCount);
  }

  get incidentUnavailableForDispatch(): boolean {
    const status = (this.detail?.incident.status ?? this.incidentSummary?.status ?? '').toUpperCase();
    return (
      status === 'NEW' ||
      status === 'AT_HOSPITAL' ||
      status === 'RESOLVED' ||
      status === 'CANCELLED'
    );
  }

  get candidates(): ResponderCandidateView[] {
    const mapById = new Map<string, MapResponderMarker>();
    for (const marker of this.responderDirectory) {
      mapById.set(marker.volunteerId, marker);
    }

    const adminById = new Map<string, Record<string, unknown>>();
    for (const vol of this.adminVolunteers) {
      const uid = String(vol['userId'] ?? '');
      if (uid) adminById.set(uid, vol);
    }

    const assignedSet = new Set(this.existingResponders.map((r) => r.volunteerId));

    return this.recommendations.map((rec) => {
      const mapEntry = mapById.get(rec.responderId);
      const adminEntry = adminById.get(rec.responderId);
      const displayName =
        mapEntry?.displayName ||
        (adminEntry?.['displayName'] ? String(adminEntry['displayName']) : '') ||
        `Responder ${rec.responderId.slice(0, 8)}`;

      const activeMissionId = mapEntry?.activeMissionId ?? null;
      const busyElsewhere = Boolean(activeMissionId && activeMissionId !== this.incidentId);

      return {
        responderId: rec.responderId,
        displayName,
        score: rec.score,
        etaMinutes: rec.etaMinutes,
        matchingSkills: rec.matchingSkills ?? [],
        reasons: rec.reasons ?? [],
        alreadyOnIncident: assignedSet.has(rec.responderId),
        busyElsewhere,
        activeMissionId,
      };
    });
  }

  isSelected(responderId: string): boolean {
    return this.selectedIds.includes(responderId);
  }

  canSelectMore(): boolean {
    return this.selectedIds.length < this.remainingSlots;
  }

  toggleCandidate(candidate: ResponderCandidateView): void {
    if (this.submitting || this.incidentUnavailableForDispatch) return;

    const existingIdx = this.selectedIds.indexOf(candidate.responderId);
    if (existingIdx >= 0) {
      this.selectedIds = this.selectedIds.filter((id) => id !== candidate.responderId);
      return;
    }

    if (candidate.alreadyOnIncident || candidate.busyElsewhere || !this.canSelectMore()) {
      return;
    }

    const slotIndex = Math.min(
      DEFAULT_TASK_SLOTS.length - 1,
      this.activeResponderCount + this.selectedIds.length,
    );
    const defaultTask = DEFAULT_TASK_SLOTS[slotIndex];

    if (!this.draftTasks[candidate.responderId]) {
      this.draftTasks[candidate.responderId] = {
        taskPreset: defaultTask,
        customTaskType: '',
        taskNotes: '',
      };
    }

    this.selectedIds = [...this.selectedIds, candidate.responderId];
  }

  draftFor(responderId: string): DraftTaskConfig {
    if (!this.draftTasks[responderId]) {
      this.draftTasks[responderId] = {
        taskPreset: 'PRIMARY_RESPONSE',
        customTaskType: '',
        taskNotes: '',
      };
    }
    return this.draftTasks[responderId];
  }

  candidateName(responderId: string): string {
    return (
      this.candidates.find((c) => c.responderId === responderId)?.displayName ??
      `Responder ${responderId.slice(0, 8)}`
    );
  }

  onSubmit(): void {
    if (
      !this.incidentId ||
      this.selectedIds.length === 0 ||
      this.selectedIds.length > this.remainingSlots ||
      this.remainingSlots === 0 ||
      this.submitting ||
      this.incidentUnavailableForDispatch
    ) {
      return;
    }
    const responders: ResponderAssignmentItem[] = this.selectedIds.map((volunteerId) => {
      const draft = this.draftFor(volunteerId);
      const rawType =
        draft.taskPreset === 'CUSTOM' ? draft.customTaskType.trim() : draft.taskPreset.trim();
      const taskType = rawType ? rawType.toUpperCase().slice(0, 64) : undefined;
      const rawNotes = draft.taskNotes.trim();
      const taskNotes = rawNotes ? rawNotes.slice(0, 500) : undefined;
      return {
        volunteerId,
        ...(taskType ? { taskType } : {}),
        ...(taskNotes ? { taskNotes } : {}),
      };
    });

    this.submitResponders.emit({
      incidentId: this.incidentId,
      responders,
    });
  }

  onRefresh(): void {
    if (this.incidentId) {
      this.refreshDetail.emit(this.incidentId);
    }
  }
}
