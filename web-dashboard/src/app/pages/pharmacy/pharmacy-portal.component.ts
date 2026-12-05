import { Component, OnDestroy, OnInit, signal } from '@angular/core';
import { CommonModule } from '@angular/common';
import { FormsModule } from '@angular/forms';
import { Subscription } from 'rxjs';
import { AppStateService } from '../../core/app-state.service';
import { AuthService } from '../../core/auth.service';
import { EccApiService } from '../../core/ecc-api.service';
import {
  MedicalDeliveryItem,
  MedicineAssistanceItem,
  MedicineDonationItem,
  MedicineItem,
  MedicineOrderItem,
  PharmacyInventoryItem,
  PharmacyItem,
} from '../../core/ecc.models';
import { formatTime, statusClass } from '../../core/format.utils';
import { translateEnum } from '../../core/i18n';
import { RealtimeService } from '../../core/realtime.service';

@Component({
  selector: 'app-pharmacy-portal',
  standalone: true,
  imports: [CommonModule, FormsModule],
  template: `
    <div class="r5-safety-banner" role="note">
      {{ appState.t().pharmacySafetyDisclaimer }}
    </div>

    <section class="card-panel">
      <div class="panel-header">
        <div>
          <h2>{{ activePharmacy()?.name ?? 'Smart Pharmacy Portal' }}</h2>
          <p class="panel-sub">
            {{ activePharmacy()?.address ?? '' }}
            @if (activePharmacy()?.openingHours) { • {{ activePharmacy()?.openingHours }} }
          </p>
        </div>
        <div class="panel-controls">
          @if (pharmacies().length > 1) {
            <select [ngModel]="selectedPharmacyId()" (ngModelChange)="selectPharmacy($event)" aria-label="Select Pharmacy">
              @for (ph of pharmacies(); track ph.id) {
                <option [value]="ph.id">{{ ph.name }}</option>
              }
            </select>
          }
        </div>
      </div>

      <!-- Inventory & Medicine Catalog -->
      <h3>Inventory &amp; Catalog</h3>
      <div class="catalog-create-row">
        <input type="text" [(ngModel)]="newMedName" placeholder="Medicine name" />
        <input type="text" [(ngModel)]="newMedIngredient" placeholder="Active ingredient" />
        <label class="inline-check"><input type="checkbox" [(ngModel)]="newMedRx" /> Rx Required</label>
        <label class="inline-check"><input type="checkbox" [(ngModel)]="newMedEmergency" /> Emergency Supply</label>
        <button type="button" class="btn-sm btn-primary" [disabled]="!newMedName.trim()" (click)="addMedicine()">Add Medicine</button>
      </div>

      <div class="table-wrap">
        <table class="ecc-table">
          <thead>
            <tr>
              <th scope="col">{{ appState.t().colMedicine }}</th>
              <th scope="col">Rx / Emergency</th>
              <th scope="col">Stock Qty</th>
              <th scope="col">Unit Price</th>
              <th scope="col">{{ appState.t().colAction }}</th>
            </tr>
          </thead>
          <tbody>
            @for (inv of inventory(); track inv.inventoryId) {
              <tr>
                <td>
                  <strong>{{ inv.medicineName }}</strong>
                  @if (inv.activeIngredient) {
                    <div class="muted">{{ inv.activeIngredient }} • {{ inv.dosageForm ?? '' }}</div>
                  }
                </td>
                <td>
                  @if (inv.prescriptionRequired) { <span class="status-pill status-warning">RX</span> }
                  @if (inv.isEmergencySupply) { <span class="status-pill status-info">ER</span> }
                </td>
                <td><input type="number" min="0" class="num-input" [(ngModel)]="stockDraft[inv.medicineId]" /></td>
                <td><input type="number" min="0" step="0.5" class="num-input" [(ngModel)]="priceDraft[inv.medicineId]" /></td>
                <td>
                  <button type="button" class="btn-sm btn-primary" (click)="saveStock(inv.medicineId)">{{ appState.t().save }}</button>
                </td>
              </tr>
            } @empty {
              <tr><td colspan="5" class="empty-cell">{{ appState.t().noData }}</td></tr>
            }
          </tbody>
        </table>
      </div>

      @if (allMedicines().length && selectedPharmacyId()) {
        <div class="catalog-add-stock">
          <select [(ngModel)]="stockAddMedicineId" aria-label="Medicine to stock">
            <option value="">-- Stock catalog medicine --</option>
            @for (m of allMedicines(); track m.id) {
              <option [value]="m.id">{{ m.name }} {{ m.prescriptionRequired ? '(Rx)' : '(OTC)' }}</option>
            }
          </select>
          <input type="number" min="0" class="num-input" [(ngModel)]="stockAddQty" placeholder="Qty" />
          <input type="number" min="0" step="0.5" class="num-input" [(ngModel)]="stockAddPrice" placeholder="Price" />
          <button type="button" class="btn-sm btn-outline" [disabled]="!stockAddMedicineId" (click)="addCatalogStock()">Set Stock</button>
        </div>
      }
    </section>

    <section class="card-panel">
      <div class="panel-header">
        <div>
          <h2>Pharmacy Orders &amp; Rx Verification</h2>
          <p class="panel-sub">Rx-required orders remain in RX_PENDING until pharmacist verification.</p>
        </div>
        <span class="status-pill status-warning">{{ orders().length }} Orders</span>
      </div>
      <div class="table-wrap">
        <table class="ecc-table">
          <thead>
            <tr>
              <th scope="col">{{ appState.t().colOrderId }}</th>
              <th scope="col">{{ appState.t().colMedicine }}</th>
              <th scope="col">{{ appState.t().colPatient }}</th>
              <th scope="col">{{ appState.t().colQty }}</th>
              <th scope="col">Rx Ref</th>
              <th scope="col">{{ appState.t().colStatus }}</th>
              <th scope="col">{{ appState.t().colActions }}</th>
            </tr>
          </thead>
          <tbody>
            @for (ord of orders(); track ord.id) {
              <tr>
                <td class="mono id-cell">{{ ord.id.slice(0, 8) }}…</td>
                <td><strong>{{ ord.medicineName ?? ord.medicineId.slice(0, 8) }}</strong></td>
                <td>{{ ord.patientDisplayName ?? 'Patient' }}</td>
                <td><strong>{{ ord.quantity }}</strong></td>
                <td class="mono">{{ ord.prescriptionReference ?? 'OTC' }}</td>
                <td>
                  <span class="status-pill" [ngClass]="statusClass(ord.orderStatus)">
                    {{ translateEnum(appState.lang(), ord.orderStatus) }}
                  </span>
                </td>
                <td class="action-cell">
                  @if (ord.orderStatus === 'RX_PENDING') {
                    <button type="button" class="btn-sm btn-primary" (click)="verifyRx(ord.id, true)">{{ appState.t().approve }} Rx</button>
                    <button type="button" class="btn-sm btn-outline" (click)="verifyRx(ord.id, false)">{{ appState.t().reject }} Rx</button>
                  }
                  @if (ord.orderStatus === 'PLACED' || ord.orderStatus === 'APPROVED' || ord.orderStatus === 'CONFIRMED') {
                    <button type="button" class="btn-sm btn-primary" (click)="advanceOrderStatus(ord.id, 'DISPENSED')">Dispense</button>
                  }
                  @if (ord.orderStatus === 'PLACED' || ord.orderStatus === 'APPROVED' || ord.orderStatus === 'DISPENSED') {
                    <button type="button" class="btn-sm btn-outline" (click)="advanceOrderStatus(ord.id, 'DISPATCHED')">{{ appState.t().dispatch }}</button>
                  }
                  @if (ord.orderStatus === 'DISPENSED' || ord.orderStatus === 'DISPATCHED') {
                    <button type="button" class="btn-sm btn-outline" (click)="advanceOrderStatus(ord.id, 'COMPLETED')">{{ appState.t().complete }}</button>
                  }
                </td>
              </tr>
            } @empty {
              <tr><td colspan="7" class="empty-cell">{{ appState.t().noData }}</td></tr>
            }
          </tbody>
        </table>
      </div>
    </section>

    <section class="card-panel">
      <div class="panel-header">
        <div>
          <h2>Medicine Donations Inspection Queue</h2>
          <p class="panel-sub">Expired lots are blocked automatically; sealed packaging required.</p>
        </div>
        <span class="status-pill status-info">{{ donations().length }} Lots</span>
      </div>
      <div class="table-wrap">
        <table class="ecc-table">
          <thead>
            <tr>
              <th scope="col">{{ appState.t().colMedicine }}</th>
              <th scope="col">{{ appState.t().colQty }}</th>
              <th scope="col">Expiry</th>
              <th scope="col">{{ appState.t().colStatus }}</th>
              <th scope="col">{{ appState.t().colActions }}</th>
            </tr>
          </thead>
          <tbody>
            @for (don of donations(); track don.id) {
              <tr>
                <td>
                  <strong>{{ don.medicineName }}</strong>
                  <div class="muted">{{ don.donorDisplayName ?? 'Donor' }} {{ don.isPrescriptionMedicine ? '• Rx' : '' }}</div>
                </td>
                <td>{{ don.remainingQuantity }} / {{ don.quantity }}</td>
                <td class="mono">{{ don.expiryDate }}</td>
                <td><span class="status-pill" [ngClass]="statusClass(don.status)">{{ translateEnum(appState.lang(), don.status) }}</span></td>
                <td class="action-cell">
                  @if (don.status === 'SUBMITTED' || don.status === 'INSPECTION_SCHEDULED') {
                    <button type="button" class="btn-sm btn-primary" (click)="reviewDonation(don.id, 'APPROVED_STOCKED')">{{ appState.t().approve }}</button>
                    <button type="button" class="btn-sm btn-outline" (click)="reviewDonation(don.id, 'REJECTED')">{{ appState.t().reject }}</button>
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

    <section class="card-panel">
      <div class="panel-header">
        <div>
          <h2>Medicine Assistance Allocation</h2>
          <p class="panel-sub">Allocate approved donated lots to verified assistance requests.</p>
        </div>
      </div>
      <div class="table-wrap">
        <table class="ecc-table">
          <thead>
            <tr>
              <th scope="col">{{ appState.t().colMedicine }}</th>
              <th scope="col">{{ appState.t().colPatient }}</th>
              <th scope="col">{{ appState.t().colQty }}</th>
              <th scope="col">{{ appState.t().colStatus }}</th>
              <th scope="col">{{ appState.t().colActions }}</th>
            </tr>
          </thead>
          <tbody>
            @for (req of assistanceRequests(); track req.id) {
              <tr>
                <td><strong>{{ req.requestedMedicineName }}</strong></td>
                <td>{{ req.beneficiaryDisplayName ?? 'Beneficiary' }}</td>
                <td>{{ req.quantityRequested }}</td>
                <td><span class="status-pill" [ngClass]="statusClass(req.status)">{{ translateEnum(appState.lang(), req.status) }}</span></td>
                <td class="action-cell">
                  @if (req.status === 'PENDING' || req.status === 'UNDER_REVIEW') {
                    <select [(ngModel)]="allocationDonationByReq[req.id]" aria-label="Donation lot">
                      <option value="">-- Lot --</option>
                      @for (don of approvedDonations(); track don.id) {
                        <option [value]="don.id">{{ don.medicineName }} (rem {{ don.remainingQuantity }})</option>
                      }
                    </select>
                    <button type="button" class="btn-sm btn-primary" [disabled]="!allocationDonationByReq[req.id]" (click)="allocateAssistance(req.id, 'ALLOCATED')">Allocate</button>
                    <button type="button" class="btn-sm btn-outline" (click)="rejectAssistance(req.id)">{{ appState.t().reject }}</button>
                  }
                  @if (req.status === 'ALLOCATED') {
                    <button type="button" class="btn-sm btn-primary" (click)="advanceAssistance(req.id, 'FULFILLED')">{{ appState.t().complete }}</button>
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

    <section class="card-panel">
      <div class="panel-header">
        <div>
          <h2>Active Medical Deliveries</h2>
        </div>
        <span class="status-pill status-info">{{ deliveries().length }} Tracked</span>
      </div>
      <div class="table-wrap">
        <table class="ecc-table">
          <thead>
            <tr>
              <th scope="col">{{ appState.t().colTrackingCode }}</th>
              <th scope="col">{{ appState.t().colCourier }}</th>
              <th scope="col">{{ appState.t().colEtaCol }}</th>
              <th scope="col">{{ appState.t().colDestination }}</th>
              <th scope="col">{{ appState.t().colStatus }}</th>
              <th scope="col">{{ appState.t().colActions }}</th>
            </tr>
          </thead>
          <tbody>
            @for (d of deliveries(); track d.id) {
              <tr>
                <td class="mono"><strong>{{ d.trackingCode }}</strong></td>
                <td>{{ d.courierName ?? '—' }}</td>
                <td><strong>{{ d.etaMinutes ?? '—' }} {{ appState.t().minUnit }}</strong></td>
                <td>{{ d.deliveryAddress ?? '—' }}</td>
                <td><span class="status-pill" [ngClass]="statusClass(d.deliveryStatus)">{{ translateEnum(appState.lang(), d.deliveryStatus) }}</span></td>
                <td class="action-cell">
                  @if (d.deliveryStatus !== 'DELIVERED') {
                    <button type="button" class="btn-sm btn-primary" (click)="advanceDeliveryStatus(d.trackingCode, 'DELIVERED')">Mark Delivered</button>
                  }
                </td>
              </tr>
            } @empty {
              <tr><td colspan="6" class="empty-cell">{{ appState.t().noData }}</td></tr>
            }
          </tbody>
        </table>
      </div>
    </section>
  `,
  styles: [
    `
      .catalog-create-row,
      .catalog-add-stock {
        display: flex;
        flex-wrap: wrap;
        gap: 8px;
        align-items: center;
        margin-bottom: 12px;
        margin-top: 8px;
      }
      .catalog-create-row input[type='text'],
      .catalog-add-stock select {
        padding: 7px 10px;
        border: 1px solid #cbd5e1;
        border-radius: 8px;
      }
      .inline-check {
        display: inline-flex;
        align-items: center;
        gap: 5px;
        font-size: 12.5px;
        font-weight: 600;
      }
    `,
  ],
})
export class PharmacyPortalComponent implements OnInit, OnDestroy {
  readonly pharmacies = signal<PharmacyItem[]>([]);
  readonly selectedPharmacyId = signal<string>('');
  readonly activePharmacy = signal<PharmacyItem | null>(null);
  readonly inventory = signal<PharmacyInventoryItem[]>([]);
  readonly allMedicines = signal<MedicineItem[]>([]);
  readonly orders = signal<MedicineOrderItem[]>([]);
  readonly donations = signal<MedicineDonationItem[]>([]);
  readonly assistanceRequests = signal<MedicineAssistanceItem[]>([]);
  readonly deliveries = signal<MedicalDeliveryItem[]>([]);

  stockDraft: Record<string, number> = {};
  priceDraft: Record<string, number> = {};
  allocationDonationByReq: Record<string, string> = {};

  newMedName = '';
  newMedIngredient = '';
  newMedRx = false;
  newMedEmergency = true;

  stockAddMedicineId = '';
  stockAddQty = 20;
  stockAddPrice = 25;

  readonly formatTime = formatTime;
  readonly statusClass = statusClass;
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

  approvedDonations(): MedicineDonationItem[] {
    return this.donations().filter((d) => d.status === 'APPROVED_STOCKED' && d.remainingQuantity > 0);
  }

  loadAll(): void {
    this.api.getPharmacies().subscribe({
      next: (list) => {
        this.pharmacies.set(list);
        const myId = this.auth.currentUser()?.id;
        const owned = list.find((p) => p.ownerUserId === myId) ?? list[0];
        if (owned) {
          this.selectPharmacy(this.selectedPharmacyId() || owned.id);
        }
      },
      error: (err) => this.appState.handleHttpError(err, 'Failed to load pharmacies.', this.auth.apiBase),
    });

    this.api.searchMedicines().subscribe({
      next: (meds) => this.allMedicines.set(meds),
      error: (err) => this.appState.handleHttpError(err, 'Failed to load medicines catalog.', this.auth.apiBase),
    });

    this.api.getDeliveries().subscribe({
      next: (list) => this.deliveries.set(list),
      error: (err) => this.appState.handleHttpError(err, 'Failed to load deliveries.', this.auth.apiBase),
    });

    this.api.getMedicineDonations().subscribe({
      next: (list) => this.donations.set(list),
      error: (err) => this.appState.handleHttpError(err, 'Failed to load medicine donations.', this.auth.apiBase),
    });

    this.api.getAssistanceRequests().subscribe({
      next: (list) => this.assistanceRequests.set(list),
      error: (err) => this.appState.handleHttpError(err, 'Failed to load assistance requests.', this.auth.apiBase),
    });
  }

  selectPharmacy(pharmacyId: string): void {
    this.selectedPharmacyId.set(pharmacyId);
    const match = this.pharmacies().find((p) => p.id === pharmacyId) ?? null;
    this.activePharmacy.set(match);
    if (pharmacyId) {
      this.realtime.subscribePortalTopic('pharmacy', pharmacyId);
      this.api.getPharmacyInventory(pharmacyId).subscribe({
        next: (items) => {
          this.inventory.set(items);
          for (const it of items) {
            this.stockDraft[it.medicineId] = it.stockQuantity;
            this.priceDraft[it.medicineId] = Number(it.unitPrice ?? 0);
          }
        },
        error: (err) => this.appState.handleHttpError(err, 'Failed to load pharmacy inventory.', this.auth.apiBase),
      });

      this.api.getPharmacyOrders(pharmacyId).subscribe({
        next: (list) => this.orders.set(list),
        error: (err) => {
          if (err?.status === 403) {
            this.api.getPendingMedicineOrders().subscribe({
              next: (pending) => this.orders.set(pending),
              error: (e2) => this.appState.handleHttpError(e2, 'Failed to load pharmacy orders.', this.auth.apiBase),
            });
          } else {
            this.appState.handleHttpError(err, 'Failed to load pharmacy orders.', this.auth.apiBase);
          }
        },
      });
    }
  }

  addMedicine(): void {
    this.api
      .createMedicine({
        name: this.newMedName.trim(),
        activeIngredient: this.newMedIngredient.trim() || undefined,
        prescriptionRequired: this.newMedRx,
        isEmergencySupply: this.newMedEmergency,
      })
      .subscribe({
        next: () => {
          this.newMedName = '';
          this.newMedIngredient = '';
          this.appState.showBanner('Medicine added to catalog.', 'success');
          this.loadAll();
        },
        error: (err) => this.appState.handleHttpError(err, 'Failed to create medicine.', this.auth.apiBase),
      });
  }

  saveStock(medicineId: string): void {
    const pid = this.selectedPharmacyId();
    if (!pid) return;
    this.api
      .updatePharmacyInventory(pid, medicineId, Number(this.stockDraft[medicineId] ?? 0), Number(this.priceDraft[medicineId] ?? 0))
      .subscribe({
        next: () => {
          this.appState.showBanner('Pharmacy stock updated.', 'success');
          this.selectPharmacy(pid);
        },
        error: (err) => this.appState.handleHttpError(err, 'Failed to update stock.', this.auth.apiBase),
      });
  }

  addCatalogStock(): void {
    const pid = this.selectedPharmacyId();
    if (!pid || !this.stockAddMedicineId) return;
    this.api
      .updatePharmacyInventory(pid, this.stockAddMedicineId, Number(this.stockAddQty), Number(this.stockAddPrice))
      .subscribe({
        next: () => {
          this.appState.showBanner('Catalog item stocked.', 'success');
          this.stockAddMedicineId = '';
          this.selectPharmacy(pid);
        },
        error: (err) => this.appState.handleHttpError(err, 'Failed to stock medicine.', this.auth.apiBase),
      });
  }

  verifyRx(orderId: string, approved: boolean): void {
    this.api
      .verifyPrescription(orderId, approved, approved ? 'Verified by pharmacist' : 'Invalid prescription reference')
      .subscribe({
        next: () => {
          this.appState.showBanner(approved ? 'Prescription verified and order approved.' : 'Prescription rejected.', 'success');
          this.selectPharmacy(this.selectedPharmacyId());
        },
        error: (err) => this.appState.handleHttpError(err, 'Failed to verify prescription.', this.auth.apiBase),
      });
  }

  advanceOrderStatus(orderId: string, status: string): void {
    this.api.updateMedicineOrderStatus(orderId, status).subscribe({
      next: () => {
        this.appState.showBanner(`Pharmacy order updated to ${status}.`, 'success');
        this.loadAll();
      },
      error: (err) => this.appState.handleHttpError(err, 'Unable to update order status.', this.auth.apiBase),
    });
  }

  advanceDeliveryStatus(trackingCode: string, status: string): void {
    this.api.updateDeliveryStatus(trackingCode, status).subscribe({
      next: () => {
        this.appState.showBanner(`Delivery ${trackingCode} marked ${status}.`, 'success');
        this.loadAll();
      },
      error: (err) => this.appState.handleHttpError(err, 'Unable to update delivery status.', this.auth.apiBase),
    });
  }

  reviewDonation(id: string, status: string): void {
    this.api.reviewMedicineDonation(id, status).subscribe({
      next: () => {
        this.appState.showBanner(`Medicine donation marked ${status}.`, 'success');
        this.loadAll();
      },
      error: (err) => this.appState.handleHttpError(err, 'Failed to review donation.', this.auth.apiBase),
    });
  }

  allocateAssistance(reqId: string, status: string): void {
    const donationId = this.allocationDonationByReq[reqId];
    this.api.allocateAssistanceRequest(reqId, { donationId, status }).subscribe({
      next: () => {
        this.appState.showBanner('Assistance request allocated from donated lot.', 'success');
        this.loadAll();
      },
      error: (err) => this.appState.handleHttpError(err, 'Failed to allocate assistance request.', this.auth.apiBase),
    });
  }

  rejectAssistance(reqId: string): void {
    this.api.allocateAssistanceRequest(reqId, { status: 'REJECTED', reviewNotes: 'Unable to fulfill' }).subscribe({
      next: () => {
        this.appState.showBanner('Assistance request rejected.', 'success');
        this.loadAll();
      },
      error: (err) => this.appState.handleHttpError(err, 'Failed to reject assistance request.', this.auth.apiBase),
    });
  }

  advanceAssistance(reqId: string, status: string): void {
    this.api.allocateAssistanceRequest(reqId, { status }).subscribe({
      next: () => {
        this.appState.showBanner(`Assistance request marked ${status}.`, 'success');
        this.loadAll();
      },
      error: (err) => this.appState.handleHttpError(err, 'Failed to update assistance request.', this.auth.apiBase),
    });
  }
}
