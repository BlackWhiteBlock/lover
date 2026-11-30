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
  linked: boolean;
  nickname: string;
  partnerNickname: string | null;
  phone: string;
  profileCompleted: boolean;
}

export interface AdminUserDetail {
  counts: { anniversaries: number; letters: number; media: number };
  couple: {
    createdAt: string;
    id: string;
    lovingDays: number | null;
    partnerId: string;
    partnerNickname: string;
    partnerPhone: string;
    togetherDate: string | null;
  } | null;
  pendingBinds: Array<{
    createdAt: string;
    expiresAt: string;
    id: string;
    requesterNickname: string;
    requesterPhone: string;
    status: string;
    targetNickname: string;
    targetPhone: string;
  }>;
  user: {
    birthday: string | null;
    createdAt: string;
    disabledAt: string | null;
    gender: string | null;
    id: string;
    nickname: string;
    phone: string;
    profileCompleted: boolean;
  };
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

export function listUsers(params: { limit: number; offset: number; q?: string }) {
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
