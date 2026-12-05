import { TestBed } from '@angular/core/testing';
import { ResponderDispatchPanelComponent } from './responder-dispatch-panel.component';

describe('ResponderDispatchPanelComponent', () => {
  beforeEach(async () => {
    await TestBed.configureTestingModule({
      imports: [ResponderDispatchPanelComponent],
    }).compileComponents();
  });

  it('enriches recommendations with responder names, enforces 3-slot cap, and emits assignment payload', () => {
    const fixture = TestBed.createComponent(ResponderDispatchPanelComponent);
    const comp = fixture.componentInstance;

    comp.incidentId = 'inc-001';
    comp.detail = {
      incident: {
        id: 'inc-001',
        emergencyType: 'CARDIAC',
        status: 'RESPONDER_ASSIGNED',
        priority: 'CRITICAL',
        location: { latitude: 30.0478, longitude: 31.2388 },
        createdAt: '2026-11-25T19:00:00Z',
      },
      notes: null,
      timeline: [],
      responders: [
        {
          volunteerId: 'vol-existing',
          displayName: 'Existing Hero',
          status: 'ACCEPTED',
          taskType: 'PRIMARY_RESPONSE',
          taskNotes: null,
          etaMinutes: 4,
          assignedAt: '2026-11-25T19:01:00Z',
          updatedAt: '2026-11-25T19:01:00Z',
          latitude: 30.0444,
          longitude: 31.2357,
        },
      ],
    };
    comp.recommendations = [
      {
        responderId: 'vol-existing',
        score: 99,
        etaMinutes: 2,
        matchingSkills: ['CPR', 'AED'],
        reasons: ['already on scene'],
      },
      {
        responderId: 'vol-2',
        score: 91,
        etaMinutes: 5,
        matchingSkills: ['CPR', 'AED'],
        reasons: ['0.8 km estimated distance'],
      },
      {
        responderId: 'vol-3',
        score: 85,
        etaMinutes: 7,
        matchingSkills: ['CPR'],
        reasons: ['1.2 km estimated distance'],
      },
      {
        responderId: 'vol-4',
        score: 79,
        etaMinutes: 9,
        matchingSkills: ['AED'],
        reasons: ['1.9 km estimated distance'],
      },
    ];
    comp.responderDirectory = [
      {
        volunteerId: 'vol-2',
        displayName: 'Nadia Hassan',
        latitude: 30.045,
        longitude: 31.236,
        available: true,
        activeMissionId: null,
        taskType: null,
        distanceKm: null,
        skills: ['CPR', 'AED'],
      },
      {
        volunteerId: 'vol-3',
        displayName: 'Omar Tarek',
        latitude: 30.046,
        longitude: 31.237,
        available: true,
        activeMissionId: null,
        taskType: null,
        distanceKm: null,
        skills: ['CPR'],
      },
      {
        volunteerId: 'vol-4',
        displayName: 'Busy Responder',
        latitude: 30.049,
        longitude: 31.24,
        available: true,
        activeMissionId: 'other-incident-99',
        taskType: 'PRIMARY_RESPONSE',
        distanceKm: null,
        skills: ['AED'],
      },
    ];

    fixture.detectChanges();

    expect(comp.activeResponderCount).toBe(1);
    expect(comp.remainingSlots).toBe(2);

    const candidates = comp.candidates;
    expect(candidates[0].alreadyOnIncident).toBe(true);
    expect(candidates[1].displayName).toBe('Nadia Hassan');
    expect(candidates[3].busyElsewhere).toBe(true);

    // Try selecting existing and busy candidates — both must be ignored
    comp.toggleCandidate(candidates[0]);
    comp.toggleCandidate(candidates[3]);
    expect(comp.selectedIds).toEqual([]);

    // Select 2 valid candidates (remainingSlots = 2)
    comp.toggleCandidate(candidates[1]);
    comp.toggleCandidate(candidates[2]);
    expect(comp.selectedIds).toEqual(['vol-2', 'vol-3']);

    // Default task slot progression after 1 active responder -> TRIAGE_CPR_SUPPORT & AED_CROWD_CONTROL
    expect(comp.draftFor('vol-2').taskPreset).toBe('TRIAGE_CPR_SUPPORT');
    expect(comp.draftFor('vol-3').taskPreset).toBe('AED_CROWD_CONTROL');
    comp.draftFor('vol-2').taskNotes = 'Bring portable AED';

    let emitted: unknown = null;
    comp.submitResponders.subscribe((payload) => {
      emitted = payload;
    });
    comp.onSubmit();

    expect(emitted).toEqual({
      incidentId: 'inc-001',
      responders: [
        {
          volunteerId: 'vol-2',
          taskType: 'TRIAGE_CPR_SUPPORT',
          taskNotes: 'Bring portable AED',
        },
        {
          volunteerId: 'vol-3',
          taskType: 'AED_CROWD_CONTROL',
        },
      ],
    });
  });

  it('displays backend conflict error alert', () => {
    const fixture = TestBed.createComponent(ResponderDispatchPanelComponent);
    const comp = fixture.componentInstance;
    comp.incidentId = 'inc-001';
    comp.errorMessage = 'MAX_RESPONDERS_ASSIGNED: Maximum 3 active responders can be assigned';
    fixture.detectChanges();

    const alert = (fixture.nativeElement as HTMLElement).querySelector('[role="alert"]');
    expect(alert?.textContent).toContain('MAX_RESPONDERS_ASSIGNED');
  });

  it('clamps stale selections when remainingSlots shrinks and blocks oversized submissions', () => {
    const fixture = TestBed.createComponent(ResponderDispatchPanelComponent);
    const comp = fixture.componentInstance;
    comp.incidentId = 'inc-race';
    comp.recommendations = [
      { responderId: 'c-1', score: 92, etaMinutes: 3, matchingSkills: ['CPR'], reasons: ['near'] },
      { responderId: 'c-2', score: 88, etaMinutes: 5, matchingSkills: ['AED'], reasons: ['near'] },
    ];
    comp.detail = {
      incident: {
        id: 'inc-race',
        emergencyType: 'CARDIAC',
        status: 'SEARCHING',
        priority: 'CRITICAL',
        location: { latitude: 30.04, longitude: 31.23 },
        createdAt: '2026-11-26T10:00:00Z',
      },
      notes: null,
      timeline: [],
      responders: [],
    };
    fixture.detectChanges();

    // Select 2 candidates while 3 slots are open
    comp.toggleCandidate(comp.candidates[0]);
    comp.toggleCandidate(comp.candidates[1]);
    expect(comp.selectedIds).toEqual(['c-1', 'c-2']);

    // Now another coordinator claims 2 slots with OTHER responders -> remainingSlots becomes 1
    const updatedDetail = {
      ...comp.detail,
      responders: [
        {
          volunteerId: 'other-1',
          displayName: 'Other 1',
          status: 'ACCEPTED',
          taskType: 'PRIMARY_RESPONSE',
          taskNotes: null,
          etaMinutes: 2,
          assignedAt: null,
          updatedAt: null,
          latitude: null,
          longitude: null,
        },
        {
          volunteerId: 'other-2',
          displayName: 'Other 2',
          status: 'ARRIVED',
          taskType: 'TRIAGE_CPR_SUPPORT',
          taskNotes: null,
          etaMinutes: 4,
          assignedAt: null,
          updatedAt: null,
          latitude: null,
          longitude: null,
        },
      ],
    };
    fixture.componentRef.setInput('detail', updatedDetail);
    fixture.detectChanges();

    expect(comp.remainingSlots).toBe(1);
    expect(comp.selectedIds).toEqual(['c-1']);

    // Even if selectedIds were forcibly oversized, submit must stay disabled and not emit
    let emitted = 0;
    comp.submitResponders.subscribe(() => emitted++);
    comp.selectedIds = ['c-1', 'c-2'];
    fixture.componentRef.setInput('errorMessage', 'Simulated check');
    fixture.detectChanges();

    const submitBtn = (fixture.nativeElement as HTMLElement).querySelector(
      '.dispatch-footer button.btn-primary',
    ) as HTMLButtonElement;
    expect(submitBtn.disabled).toBe(true);
    comp.onSubmit();
    expect(emitted).toBe(0);

    // Also check Arabic copy rendering
    fixture.componentRef.setInput('lang', 'ar');
    fixture.detectChanges();
    expect((fixture.nativeElement as HTMLElement).textContent).toContain('التوجيه الذكي متعدد المستجيبين');
  });
});
