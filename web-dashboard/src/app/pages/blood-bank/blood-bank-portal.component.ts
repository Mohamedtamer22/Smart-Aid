import { Component, OnDestroy, OnInit, signal } from '@angular/core';
import { CommonModule } from '@angular/common';
import { FormsModule } from '@angular/forms';
import { Subscription } from 'rxjs';
import { AppStateService } from '../../core/app-state.service';
import { AuthService } from '../../core/auth.service';
import { EccApiService } from '../../core/ecc-api.service';
import {
  BloodBankItem,
  BloodDonationOfferItem,
  BloodInventoryItem,
  BloodRequestItem,
  MatchingDonorsResponse,
} from '../../core/ecc.models';
import {
  bloodLevelClass,
  bloodLevelPercent,
  formatTime,
  priorityClass,
  statusClass,
} from '../../core/format.utils';
import { translateEnum } from '../../core/i18n';
import { RealtimeService } from '../../core/realtime.service';

@Component({
  selector: 'app-blood-bank-portal',
  standalone: true,
  imports: [CommonModule, FormsModule],
  template: `
    <div class="r5-safety-banner" role="note">
      {{ appState.t().bloodSafetyDisclaimer }}
    </div>

    <section class="card-panel">
      <div class="panel-header">
        <div>
          <h2>{{ activeBank()?.name ?? 'Smart Blood Bank Stock' }}</h2>
          <p class="panel-sub">Donor-privacy preserving blood group inventory control.</p>
        </div>
        @if (bloodBanks().length > 1) {
          <select [ngModel]="selectedBankId()" (ngModelChange)="selectBank($event)" aria-label="Select Blood Bank">
            @for (bb of bloodBanks(); track bb.id) {
              <option [value]="bb.id">{{ bb.name }}</option>
            }
          </select>
        }
      </div>
      <div class="blood-grid">
        @for (inv of activeInventory(); track inv.id) {
          <div class="blood-tile" [ngClass]="bloodLevelClass(inv.unitsAvailable)">
            <div class="blood-tile-top">
              <span class="blood-type">{{ inv.bloodGroup }}</span>
              <span class="blood-units"><strong>{{ inv.unitsAvailable }}</strong></span>
            </div>
            <div class="blood-meter">
              <div class="blood-meter-fill" [style.width.%]="bloodLevelPercent(inv.unitsAvailable)"></div>
            </div>
            <div class="stock-edit-row">
              <input type="number" min="0" class="num-input" [(ngModel)]="unitsDraft[inv.bloodGroup]" [attr.aria-label]="inv.bloodGroup + ' units'" />
              <button type="button" class="btn-sm btn-primary" (click)="saveInventory(inv.bloodGroup)">{{ appState.t().save }}</button>
            </div>
          </div>
        } @empty {
          <div class="empty-cell">{{ appState.t().noData }}</div>
        }
      </div>
    </section>

    <section class="card-panel">
      <div class="panel-header">
        <div>
          <h2>Blood Requests Triage &amp; Allocation</h2>
          <p class="panel-sub">Atomic stock deduction on ALLOCATED / FULFILLED.</p>
        </div>
        <span class="status-pill status-warning">{{ bloodRequests().length }} Total</span>
      </div>
      <div class="table-wrap">
        <table class="ecc-table">
          <thead>
            <tr>
              <th scope="col">{{ appState.t().colBloodGroup }}</th>
              <th scope="col">{{ appState.t().colUnits }}</th>
              <th scope="col">{{ appState.t().colUrgency }}</th>
              <th scope="col">{{ appState.t().colStatus }}</th>
              <th scope="col">{{ appState.t().colActions }}</th>
            </tr>
          </thead>
          <tbody>
            @for (req of bloodRequests(); track req.id) {
              <tr>
                <td><strong class="text-red blood-badge">{{ req.bloodGroup }}</strong></td>
                <td><strong>{{ req.unitsRequested }}</strong></td>
                <td><span class="priority-badge" [ngClass]="priorityClass(req.urgency)">{{ translateEnum(appState.lang(), req.urgency) }}</span></td>
                <td><span class="status-pill" [ngClass]="statusClass(req.status)">{{ translateEnum(appState.lang(), req.status) }}</span></td>
                <td class="action-cell">
                  <button type="button" class="btn-sm btn-outline" (click)="loadMatchingDonors(req.id)">Match Donors</button>
                  @if (req.status === 'PENDING') {
                    <button type="button" class="btn-sm btn-outline" (click)="updateRequestStatus(req.id, 'APPROVED')">{{ appState.t().approve }}</button>
                    <button type="button" class="btn-sm btn-primary" (click)="updateRequestStatus(req.id, 'ALLOCATED')">Allocate</button>
                    <button type="button" class="btn-sm btn-outline" (click)="updateRequestStatus(req.id, 'REJECTED')">{{ appState.t().reject }}</button>
                  }
                  @if (req.status === 'APPROVED' || req.status === 'ALLOCATED' || req.status === 'PARTIAL') {
                    <button type="button" class="btn-sm btn-outline" (click)="updateRequestStatus(req.id, 'DISPATCHED')">{{ appState.t().dispatch }}</button>
                  }
                  @if (req.status !== 'FULFILLED' && req.status !== 'REJECTED' && req.status !== 'CANCELLED') {
                    <button type="button" class="btn-sm btn-primary" (click)="updateRequestStatus(req.id, 'FULFILLED')">Fulfill</button>
                  }
                </td>
              </tr>
            } @empty {
              <tr><td colspan="5" class="empty-cell">{{ appState.t().noData }}</td></tr>
            }
          </tbody>
        </table>
      </div>
    </section>

    @if (matchingDonors(); as md) {
      <section class="card-panel smart-er-panel">
        <div class="panel-header">
          <div>
            <h2>Preliminary ABO/Rh Compatible Donors — {{ md.requestedBloodGroup }}</h2>
            <p class="panel-sub">{{ md.preliminaryMatchDisclaimer }}</p>
          </div>
          <button type="button" class="btn-sm btn-outline" (click)="matchingDonors.set(null)">{{ appState.t().close }}</button>
        </div>
        <div class="meta-chip-row">
          @for (grp of md.compatibleDonorGroups; track grp) {
            <span class="meta-chip">{{ grp }}: {{ md.countsByBloodGroup[grp] ?? 0 }}</span>
          }
        </div>
        <div class="table-wrap" style="margin-top:10px">
          <table class="ecc-table">
            <thead>
              <tr>
                <th scope="col">Candidate</th>
                <th scope="col">{{ appState.t().colBloodGroup }}</th>
                <th scope="col">Exact Match</th>
                <th scope="col">Distance</th>
              </tr>
            </thead>
            <tbody>
              @for (d of md.donors; track $index) {
                <tr>
                  <td>{{ d.candidateLabel }}</td>
                  <td><strong class="text-red">{{ d.reportedBloodGroup }}</strong></td>
                  <td>{{ d.exactGroupMatch ? appState.t().verifiedYes : appState.t().verifiedNo }}</td>
                  <td>{{ d.distanceKm ?? '—' }} km</td>
                </tr>
              } @empty {
                <tr><td colspan="4" class="empty-cell">{{ appState.t().noData }}</td></tr>
              }
            </tbody>
          </table>
        </div>
      </section>
    }

    <section class="card-panel">
      <div class="panel-header">
        <div>
          <h2>Voluntary Blood Donation Offers</h2>
          <p class="panel-sub">Schedule donor screening and optionally credit verified bank stock on completion.</p>
        </div>
      </div>
      <div class="table-wrap">
        <table class="ecc-table">
          <thead>
            <tr>
              <th scope="col">Donor</th>
              <th scope="col">{{ appState.t().colBloodGroup }}</th>
              <th scope="col">{{ appState.t().colUnits }}</th>
              <th scope="col">{{ appState.t().colStatus }}</th>
              <th scope="col">{{ appState.t().colActions }}</th>
            </tr>
          </thead>
          <tbody>
            @for (offer of donationOffers(); track offer.id) {
              <tr>
                <td>{{ offer.donorDisplayName ?? 'Donor' }}</td>
                <td><strong class="text-red">{{ offer.reportedBloodGroup }}</strong></td>
                <td>{{ offer.unitsOffered }}</td>
                <td><span class="status-pill" [ngClass]="statusClass(offer.status)">{{ translateEnum(appState.lang(), offer.status) }}</span></td>
                <td class="action-cell">
                  @if (offer.status === 'OFFERED') {
                    <button type="button" class="btn-sm btn-outline" (click)="setOfferStatus(offer.id, 'SCHEDULED', false)">Schedule</button>
                  }
                  @if (offer.status === 'OFFERED' || offer.status === 'SCHEDULED' || offer.status === 'SCREENING_PENDING') {
                    <button type="button" class="btn-sm btn-primary" (click)="setOfferStatus(offer.id, 'COMPLETED', true)">Complete &amp; Credit Stock</button>
                    <button type="button" class="btn-sm btn-outline" (click)="setOfferStatus(offer.id, 'DEFERRED', false)">Defer</button>
                  }
                </td>
              </tr>
            } @empty {
              <tr><td colspan="5" class="empty-cell">{{ appState.t().noData }}</td></tr>
            }
          </tbody>
        </table>
      </div>
    </section>
  `,
  styles: [
    `
      .stock-edit-row {
        display: flex;
        gap: 6px;
        align-items: center;
        margin-top: 10px;
      }
    `,
  ],
})
export class BloodBankPortalComponent implements OnInit, OnDestroy {
  readonly bloodBanks = signal<BloodBankItem[]>([]);
  readonly selectedBankId = signal<string>('');
  readonly activeBank = signal<BloodBankItem | null>(null);
  readonly inventory = signal<BloodInventoryItem[]>([]);
  readonly bloodRequests = signal<BloodRequestItem[]>([]);
  readonly donationOffers = signal<BloodDonationOfferItem[]>([]);
  readonly matchingDonors = signal<MatchingDonorsResponse | null>(null);

  unitsDraft: Record<string, number> = {};

  readonly formatTime = formatTime;
  readonly priorityClass = priorityClass;
  readonly statusClass = statusClass;
  readonly bloodLevelClass = bloodLevelClass;
  readonly bloodLevelPercent = bloodLevelPercent;
  readonly translateEnum = translateEnum;

  private readonly subs = new Subscription();

  constructor(
    public readonly auth: AuthService,
    public readonly appState: AppStateService,
    private readonly api: EccApiService,
    private readonly realtime: RealtimeService,
  ) {}

  ngOnInit(): void {
    this.loadAll();
    this.subs.add(this.realtime.portalEvents$.subscribe(() => this.loadAll()));
    this.subs.add(this.realtime.connected$.subscribe(() => this.loadAll()));
  }

  ngOnDestroy(): void {
    this.subs.unsubscribe();
  }

  activeInventory(): BloodInventoryItem[] {
    const bid = this.selectedBankId();
    const list = this.inventory();
    return bid ? list.filter((i) => i.bloodBankId === bid) : list;
  }

  loadAll(): void {
    this.api.getBloodBanks().subscribe({
      next: (banks) => {
        this.bloodBanks.set(banks);
        const myId = this.auth.currentUser()?.id;
        const owned = banks.find((b) => b.ownerUserId === myId) ?? banks[0];
        if (owned) {
          this.selectBank(this.selectedBankId() || owned.id);
        }
      },
      error: (err) => this.appState.handleHttpError(err, 'Failed to load blood banks.', this.auth.apiBase),
    });

    this.api.getBloodInventory().subscribe({
      next: (inv) => {
        this.inventory.set(inv);
        for (const item of inv) {
          this.unitsDraft[item.bloodGroup] = item.unitsAvailable;
        }
      },
      error: (err) => this.appState.handleHttpError(err, 'Failed to load blood inventory.', this.auth.apiBase),
    });

    this.api.getBloodRequests().subscribe({
      next: (reqs) => this.bloodRequests.set(reqs),
      error: (err) => this.appState.handleHttpError(err, 'Failed to load blood requests.', this.auth.apiBase),
    });

    this.api.getBloodDonationOffers().subscribe({
      next: (offers) => this.donationOffers.set(offers),
      error: (err) => this.appState.handleHttpError(err, 'Failed to load donation offers.', this.auth.apiBase),
    });
  }

  selectBank(bankId: string): void {
    this.selectedBankId.set(bankId);
    this.activeBank.set(this.bloodBanks().find((b) => b.id === bankId) ?? null);
    if (bankId) {
      this.realtime.subscribePortalTopic('blood-bank', bankId);
      for (const item of this.activeInventory()) {
        this.unitsDraft[item.bloodGroup] = item.unitsAvailable;
      }
    }
  }

  saveInventory(bloodGroup: string): void {
    const bankId = this.selectedBankId();
    if (!bankId) return;
    this.api.updateBloodInventory(bankId, bloodGroup, Number(this.unitsDraft[bloodGroup] ?? 0)).subscribe({
      next: () => {
        this.appState.showBanner(`Blood group ${bloodGroup} stock updated.`, 'success');
        this.loadAll();
      },
      error: (err) => this.appState.handleHttpError(err, 'Failed to update blood inventory.', this.auth.apiBase),
    });
  }

  updateRequestStatus(requestId: string, status: string): void {
    const bankId = this.selectedBankId() || undefined;
    this.api.updateBloodRequestStatus(requestId, status, undefined, bankId).subscribe({
      next: () => {
        this.appState.showBanner(`Blood request updated to ${status}.`, 'success');
        this.loadAll();
      },
      error: (err) => this.appState.handleHttpError(err, 'Unable to update blood request status.', this.auth.apiBase),
    });
  }

  loadMatchingDonors(requestId: string): void {
    this.api.getMatchingDonors(requestId).subscribe({
      next: (res) => this.matchingDonors.set(res),
      error: (err) => this.appState.handleHttpError(err, 'Failed to load compatible donors.', this.auth.apiBase),
    });
  }

  setOfferStatus(offerId: string, status: string, creditInventory: boolean): void {
    this.api.updateBloodDonationOfferStatus(offerId, { status, creditInventory }).subscribe({
      next: () => {
        this.appState.showBanner(`Donation offer marked ${status}.`, 'success');
        this.loadAll();
      },
      error: (err) => this.appState.handleHttpError(err, 'Failed to update donation offer.', this.auth.apiBase),
    });
  }
}
