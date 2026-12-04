import { Component, OnInit, signal } from '@angular/core';
import { CommonModule } from '@angular/common';
import { FormsModule } from '@angular/forms';
import { ActivatedRoute, Router } from '@angular/router';
import { AppStateService } from '../../core/app-state.service';
import { AuthService } from '../../core/auth.service';
import { isNetworkError, parseApiErrorMessage } from '../../core/ecc.models';
import { defaultRouteForRoles } from '../../core/role-routing';

@Component({
  selector: 'app-login-page',
  standalone: true,
  imports: [CommonModule, FormsModule],
  template: `
    <div class="auth-backdrop">
      <div class="auth-grid-overlay" aria-hidden="true"></div>
      <div class="auth-shell">
        <section class="auth-hero">
          <div class="hero-top-badge">
            <span class="brand-pulse"></span>
            <span>{{ appState.t().heroBadge }}</span>
          </div>

          <div class="hero-logo-row">
            <div class="hero-emblem" aria-hidden="true">
              <svg viewBox="0 0 32 32" width="28" height="28" fill="none">
                <path d="M16 4L27 8.5V16.2C27 22.8 22.2 27.6 16 29.5C9.8 27.6 5 22.8 5 16.2V8.5L16 4Z" stroke="currentColor" stroke-width="2" fill="rgba(255,255,255,0.12)" />
                <path d="M9.5 16.5H13L14.8 12.5L17.4 20.2L19.4 16.5H22.5" stroke="#fff" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round" />
              </svg>
            </div>
            <div>
              <div class="hero-brand-name">{{ appState.t().heroBrandName }}</div>
              <div class="hero-brand-team">{{ appState.t().heroBrandTeam }}</div>
            </div>
          </div>

          <h1 class="hero-headline">{{ appState.t().heroHeadlineLine1 }}<br />{{ appState.t().heroHeadlineLine2 }}</h1>
          <p class="hero-copy">{{ appState.t().heroCopy }}</p>

          <div class="hero-pillars">
            <div class="pillar-item">
              <div class="pillar-icon blue">
                <svg viewBox="0 0 24 24" width="18" height="18" fill="none" stroke="currentColor" stroke-width="2">
                  <path d="M22 12h-4l-3 9L9 3l-3 9H2" stroke-linecap="round" stroke-linejoin="round"/>
                </svg>
              </div>
              <div>
                <div class="pillar-title">{{ appState.t().pillar1Title }}</div>
                <div class="pillar-sub">{{ appState.t().pillar1Sub }}</div>
              </div>
            </div>
            <div class="pillar-item">
              <div class="pillar-icon teal">
                <svg viewBox="0 0 24 24" width="18" height="18" fill="none" stroke="currentColor" stroke-width="2">
                  <path d="M12 2L2 7l10 5 10-5-10-5zM2 17l10 5 10-5M2 12l10 5 10-5" stroke-linecap="round" stroke-linejoin="round"/>
                </svg>
              </div>
              <div>
                <div class="pillar-title">{{ appState.t().pillar2Title }}</div>
                <div class="pillar-sub">{{ appState.t().pillar2Sub }}</div>
              </div>
            </div>
            <div class="pillar-item">
              <div class="pillar-icon red">
                <svg viewBox="0 0 24 24" width="18" height="18" fill="none" stroke="currentColor" stroke-width="2">
                  <path d="M12 21s-6-4.35-9-8.5C.5 9 2.5 4.5 6.5 4.5c2.2 0 4 1.3 5.5 3 1.5-1.7 3.3-3 5.5-3 4 0 6 4.5 3.5 8-3 4.15-9 8.5-9 8.5z" stroke-linecap="round" stroke-linejoin="round"/>
                </svg>
              </div>
              <div>
                <div class="pillar-title">{{ appState.t().pillar3Title }}</div>
                <div class="pillar-sub">{{ appState.t().pillar3Sub }}</div>
              </div>
            </div>
          </div>
        </section>

        <section class="auth-card">
          <div class="auth-card-top">
            <div class="auth-brand">
              <div class="brand-pulse"></div>
              <span>{{ appState.t().authBrand }}</span>
            </div>
            <div class="lang-switcher" role="group" [attr.aria-label]="appState.t().langGroupAria">
              <button type="button" class="lang-btn" [class.active]="appState.lang() === 'en'" [attr.aria-pressed]="appState.lang() === 'en'" (click)="appState.setLang('en')">
                {{ appState.t().langEn }}
              </button>
              <button type="button" class="lang-btn" [class.active]="appState.lang() === 'ar'" [attr.aria-pressed]="appState.lang() === 'ar'" (click)="appState.setLang('ar')">
                {{ appState.t().langAr }}
              </button>
            </div>
          </div>

          <h2>{{ appState.t().authTitle }}</h2>
          <p class="auth-sub">{{ appState.t().authSub }}</p>

          @if (appState.statusBanner()) {
            <div class="banner-error banner-dismissible" role="alert">
              <span>{{ appState.statusBanner() }}</span>
              <button type="button" class="banner-close" (click)="appState.dismissBanner()" [attr.aria-label]="appState.t().dismissAria">×</button>
            </div>
          }

          <form (ngSubmit)="onLogin()" class="auth-form">
            <label>
              <span>{{ appState.t().emailLabel }}</span>
              <div class="input-wrap">
                <input
                  type="email"
                  name="email"
                  autocomplete="username"
                  [(ngModel)]="email"
                  required
                  placeholder="demo.admin@smartaid.local"
                />
              </div>
            </label>
            <label>
              <span>{{ appState.t().passwordLabel }}</span>
              <div class="input-wrap has-action">
                <input
                  [type]="showPassword() ? 'text' : 'password'"
                  name="password"
                  autocomplete="current-password"
                  [(ngModel)]="password"
                  required
                  [placeholder]="appState.t().passwordPlaceholder"
                />
                <button
                  type="button"
                  class="input-toggle"
                  (click)="showPassword.set(!showPassword())"
                  [attr.aria-label]="showPassword() ? appState.t().hidePassAria : appState.t().showPassAria"
                >
                  {{ showPassword() ? appState.t().hidePass : appState.t().showPass }}
                </button>
              </div>
            </label>

            @if (loginError()) {
              <div class="banner-error" role="alert">{{ loginError() }}</div>
            }

            <button type="submit" class="btn-primary btn-block btn-lg" [disabled]="loading()">
              @if (loading()) {
                <span class="spinner" aria-hidden="true"></span>
                <span>{{ appState.t().authenticating }}</span>
              } @else {
                <span>{{ appState.t().enterCommandCenter }}</span>
                <span class="rtl-flip" aria-hidden="true">→</span>
              }
            </button>
          </form>

          <div class="sandbox-picker">
            <div class="sandbox-header">
              <span class="sandbox-title">{{ appState.t().sandboxTitle }}</span>
              <span class="sandbox-pill">{{ appState.t().sandboxPill }}</span>
            </div>
            <div class="chip-grid">
              <button type="button" class="role-chip" [class.selected]="email === 'demo.admin@smartaid.local'" (click)="selectDemoRole('demo.admin@smartaid.local')">
                <span class="chip-dot navy"></span>{{ appState.t().roleAdmin }}
              </button>
              <button type="button" class="role-chip" [class.selected]="email === 'demo.ems@smartaid.local'" (click)="selectDemoRole('demo.ems@smartaid.local')">
                <span class="chip-dot red"></span>{{ appState.t().roleEms }}
              </button>
              <button type="button" class="role-chip" [class.selected]="email === 'demo.hospital@smartaid.local'" (click)="selectDemoRole('demo.hospital@smartaid.local')">
                <span class="chip-dot blue"></span>{{ appState.t().roleHospital }}
              </button>
              <button type="button" class="role-chip" [class.selected]="email === 'demo.pharmacist@smartaid.local'" (click)="selectDemoRole('demo.pharmacist@smartaid.local')">
                <span class="chip-dot green"></span>{{ appState.t().rolePharmacist }}
              </button>
              <button type="button" class="role-chip" [class.selected]="email === 'demo.bloodbank@smartaid.local'" (click)="selectDemoRole('demo.bloodbank@smartaid.local')">
                <span class="chip-dot crimson"></span>{{ appState.t().roleBloodBank }}
              </button>
              <button type="button" class="role-chip" [class.selected]="email === 'demo.lab@smartaid.local'" (click)="selectDemoRole('demo.lab@smartaid.local')">
                <span class="chip-dot violet"></span>{{ appState.t().roleLab }}
              </button>
              <button type="button" class="role-chip" [class.selected]="email === 'demo.doctor@smartaid.local'" (click)="selectDemoRole('demo.doctor@smartaid.local')">
                <span class="chip-dot teal"></span>{{ appState.t().roleDoctor }}
              </button>
              <button type="button" class="role-chip" [class.selected]="email === 'demo.volunteer@smartaid.local'" (click)="selectDemoRole('demo.volunteer@smartaid.local')">
                <span class="chip-dot emerald"></span>{{ appState.t().roleVolunteer }}
              </button>
              <button type="button" class="role-chip" [class.selected]="email === 'demo.user@smartaid.local'" (click)="selectDemoRole('demo.user@smartaid.local')">
                <span class="chip-dot sky"></span>{{ appState.t().roleUser }}
              </button>
            </div>
          </div>

          <div class="r5-safety-banner login-safety-note" role="note">
            {{ appState.r5Disclaimer() }}
          </div>
        </section>
      </div>
    </div>
  `,
})
export class LoginPageComponent implements OnInit {
  email = 'demo.admin@smartaid.local';
  password = '';
  readonly showPassword = signal<boolean>(false);
  readonly loading = signal<boolean>(false);
  readonly loginError = signal<string | null>(null);

  constructor(
    public readonly auth: AuthService,
    public readonly appState: AppStateService,
    private readonly router: Router,
    private readonly route: ActivatedRoute,
  ) {}

  ngOnInit(): void {
    if (this.auth.isAuthenticated()) {
      const target = this.route.snapshot.queryParamMap.get('redirect') || defaultRouteForRoles(this.auth.roles());
      void this.router.navigateByUrl(target);
    }
  }

  selectDemoRole(email: string): void {
    this.email = email;
  }

  onLogin(): void {
    this.loginError.set(null);
    this.loading.set(true);
    this.auth.login(this.email.trim(), this.password).subscribe({
      next: () => {
        this.loading.set(false);
        this.password = '';
        this.showPassword.set(false);
        this.appState.dismissBanner();
        const redirect = this.route.snapshot.queryParamMap.get('redirect');
        const target = redirect || defaultRouteForRoles(this.auth.roles());
        void this.router.navigateByUrl(target);
      },
      error: (err) => {
        this.loading.set(false);
        if (isNetworkError(err)) {
          this.loginError.set(
            this.appState.lang() === 'ar'
              ? `تعذر الوصول إلى خادم Spring Boot (${this.auth.apiBase}).`
              : `Backend offline: Spring Boot API (${this.auth.apiBase}) is unreachable.`,
          );
          return;
        }
        this.loginError.set(
          parseApiErrorMessage(
            err,
            `Authentication failed. Ensure Spring Boot API is running on ${this.auth.apiBase}.`,
          ),
        );
      },
    });
  }
}
