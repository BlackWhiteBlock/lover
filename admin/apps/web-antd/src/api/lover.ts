import { requestClient } from '#/api/request';

export interface PageResult<T> {
  items: T[];
  total: number;
}

export interface DashboardStats {
  activeCoupleCount: number;
  letterCount: number;
  mediaCount: number;
  newUserCount: number;
  pendingBindCount: number;
  pendingOutingCount: number;
  userCount: number;
}

export interface AdminUser {
  birthday: string | null;
  createdAt: string;
  disabledAt: string | null;
  gender: string | null;
  id: string;
  lastSeenAt: string | null;
  linked: boolean;
  nickname: string;
  partnerNickname: string | null;
  phone: string;
  profileCompleted: boolean;
}

export interface AdminBindRecord {
  createdAt: string;
  expiresAt: string;
  id: string;
  outgoing: boolean;
  requesterNickname: string;
  requesterPhone: string;
  resolvedAt: string | null;
  status: string;
  targetNickname: string;
  targetPhone: string;
}

export interface AdminUserDetail {
  activity: {
    activeSessions: number;
    lastSeenAt: string | null;
    sessionCount: number;
  };
  anniversaries: Array<{
    anniversaryDate: string;
    ownership: string;
    title: string;
    type: string;
  }>;
  audits: Array<{
    action: string;
    adminName: string;
    createdAt: string;
    summary: string;
  }>;
  binds: AdminBindRecord[];
  content: {
    anniversaries: number;
    capsules: number;
    letters: number;
    media: number;
    outingMedia: number;
  };
  couple: {
    createdAt: string;
    id: string;
    lovingDays: number | null;
    partnerDisabled: boolean;
    partnerId: string;
    partnerNickname: string;
    partnerPhone: string;
    togetherDate: string | null;
  } | null;
  outings: {
    accepted: number;
    cancelled: number;
    declined: number;
    pending: number;
    recent: Array<{
      createdAt: string;
      id: string;
      meetAt: string | null;
      placeName: string;
      resolvedAt: string | null;
      role: 'initiator' | 'recipient';
      status: string;
    }>;
  };
  unbindings: Array<{
    createdAt: string;
    id: string;
    requestedByUser: boolean;
    resolvedAt: string | null;
    status: string;
  }>;
  user: {
    birthday: string | null;
    createdAt: string;
    disabledAt: string | null;
    gender: string | null;
    hasAvatar: boolean;
    hasCoupleCover: boolean;
    id: string;
    nickname: string;
    phone: string;
    profileCompleted: boolean;
    updatedAt: string;
  };
}

export function formatAdminTime(value: string | null | undefined) {
  if (!value) return '—';
  if (/^\d{4}-\d{2}-\d{2}$/.test(value)) return value;
  const date = new Date(value);
  if (Number.isNaN(date.getTime())) return value;
  return new Intl.DateTimeFormat('zh-CN', {
    day: '2-digit',
    hour: '2-digit',
    hour12: false,
    minute: '2-digit',
    month: '2-digit',
    timeZone: 'Asia/Shanghai',
    year: 'numeric',
  }).format(date);
}

export interface CoupleLink {
  createdAt: string;
  endedAt: string | null;
  id: string;
  status: string;
  togetherDate: string | null;
  userANickname: string;
  userAPhone: string;
  userBNickname: string;
  userBPhone: string;
}

export interface CoupleBind {
  createdAt: string;
  expiresAt: string;
  id: string;
  requesterNickname: string;
  requesterPhone: string;
  status: string;
  targetNickname: string;
  targetPhone: string;
}

export interface OutingCity {
  areas: string[];
  city: string;
}

export interface OutingCityCatalog {
  cities: OutingCity[];
}

export interface OutingPlaceCategory {
  active: boolean;
  id?: string;
  name: string;
  sortOrder: number;
}

export interface OutingPlace {
  active: boolean;
  address?: string;
  area: string;
  category?: string;
  blurb: string;
  note?: string;
  city: string;
  id?: string;
  imageUrl?: string | null;
  latitude?: number | null;
  longitude?: number | null;
  name: string;
  sortOrder: number;
}

export interface OutingInvite {
  city: string;
  createdAt: string;
  id: string;
  initiatorNickname: string;
  placeName: string;
  recipientNickname: string;
  resolvedAt: string | null;
  status: string;
}

export interface DailyQuote {
  active: boolean;
  audience: 'both' | 'couple' | 'solo';
  author: string | null;
  body: string;
  id?: number | string;
  sortOrder: number;
}

export function getDashboard() {
  return requestClient.get<DashboardStats>('/admin/dashboard');
}

export function listUsers(params: {
  limit: number;
  linked?: 'all' | 'no' | 'yes';
  offset: number;
  q?: string;
  status?: 'active' | 'all' | 'disabled';
}) {
  return requestClient.get<PageResult<AdminUser>>('/admin/users', { params });
}

export function getUser(id: string) {
  return requestClient.get<AdminUserDetail>(`/admin/users/${id}`);
}

export function disableUser(id: string) {
  return requestClient.post(`/admin/users/${id}/disable`);
}

export function enableUser(id: string) {
  return requestClient.post(`/admin/users/${id}/enable`);
}

export function listCoupleLinks(params: {
  limit: number;
  offset: number;
  status: 'active' | 'ended';
}) {
  return requestClient.get<PageResult<CoupleLink>>('/admin/couple-links', { params });
}

export function listCoupleBinds(params: { limit: number; offset: number }) {
  return requestClient.get<PageResult<CoupleBind>>('/admin/couple-binds', { params });
}

export function listOutingCities() {
  return requestClient.get<OutingCityCatalog>('/admin/outing-cities');
}

export function listPlaceCategories() {
  return requestClient.get<{ items: OutingPlaceCategory[] }>('/admin/outing-place-categories');
}

export function createPlaceCategory(body: OutingPlaceCategory) {
  return requestClient.post<OutingPlaceCategory>('/admin/outing-place-categories', body);
}

export function updatePlaceCategory(id: string, body: OutingPlaceCategory) {
  return requestClient.post<OutingPlaceCategory>(`/admin/outing-place-categories/${id}`, body);
}

export function deletePlaceCategory(id: string) {
  return requestClient.delete(`/admin/outing-place-categories/${id}`);
}

export function listPlaces() {
  return requestClient.get<{ items: OutingPlace[] }>('/admin/outing-places');
}

export function createPlace(body: OutingPlace) {
  return requestClient.post<OutingPlace>('/admin/outing-places', body);
}

export function updatePlace(id: string, body: OutingPlace) {
  return requestClient.post<OutingPlace>(`/admin/outing-places/${id}`, body);
}

export function deletePlace(id: string) {
  return requestClient.delete(`/admin/outing-places/${id}`);
}

export function uploadPlaceImage(id: string, file: File) {
  return requestClient.upload<{ imageUrl: string }>(
    `/admin/outing-places/${id}/image`,
    { file },
    { timeout: 60_000 },
  );
}

export interface PlaceImportRow {
  active: boolean;
  address: string;
  area: string;
  blurb: string;
  category: string;
  city: string;
  imageName: string;
  message: string;
  name: string;
  row: number;
  sortOrder: number;
  status: 'create' | 'created' | 'error' | 'image_failed' | 'skip';
}

export interface PlaceImportReport {
  rows: PlaceImportRow[];
  summary: {
    create: number;
    created: number;
    error: number;
    imageFailed: number;
    skip: number;
  };
}

export function downloadPlaceImportTemplate() {
  return requestClient.download<Blob>('/admin/outing-places/import-template');
}

export function previewPlaceImport(file: File) {
  return requestClient.upload<PlaceImportReport>(
    '/admin/outing-places/import-preview',
    { file },
    { timeout: 300_000 },
  );
}

export function confirmPlaceImport(file: File) {
  return requestClient.upload<PlaceImportReport>(
    '/admin/outing-places/import',
    { file },
    { timeout: 300_000 },
  );
}

export interface PlaceImportJob {
  done: number;
  error: string | null;
  id: string;
  report: PlaceImportReport | null;
  status: 'done' | 'failed' | 'running';
  total: number;
}

export function startPlaceImport(
  file: File,
  onUploadProgress?: (percent: number) => void,
) {
  return requestClient.upload<{ id: string }>(
    '/admin/outing-places/import-jobs',
    { file },
    {
      timeout: 300_000,
      onUploadProgress(event) {
        if (!onUploadProgress || !event.total) return;
        onUploadProgress(Math.min(100, Math.round((event.loaded / event.total) * 100)));
      },
    },
  );
}

export function getPlaceImportJob(id: string) {
  return requestClient.get<PlaceImportJob>(`/admin/outing-places/import-jobs/${id}`);
}

export function listOutings(params: {
  limit: number;
  offset: number;
  status?: string;
}) {
  return requestClient.get<PageResult<OutingInvite>>('/admin/outings', { params });
}

export function listQuotes() {
  return requestClient.get<{ items: DailyQuote[] }>('/admin/quotes');
}

export function createQuote(body: DailyQuote) {
  return requestClient.post<DailyQuote>('/admin/quotes', body);
}

export function updateQuote(id: number | string, body: DailyQuote) {
  return requestClient.post<DailyQuote>(`/admin/quotes/${id}`, body);
}

export function deleteQuote(id: number | string) {
  return requestClient.delete(`/admin/quotes/${id}`);
}
