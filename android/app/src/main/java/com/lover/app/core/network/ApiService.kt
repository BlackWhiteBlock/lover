package com.lover.app.core.network

import com.lover.app.core.model.*
import retrofit2.http.Body
import retrofit2.http.DELETE
import retrofit2.http.GET
import retrofit2.http.Header
import retrofit2.http.PATCH
import retrofit2.http.Path
import retrofit2.http.POST
import retrofit2.http.PUT
import retrofit2.http.Query
import retrofit2.http.Tag

/**
 * Lover backend contract. All routes intentionally live here so a backend can
 * align without searching through UI code. Bearer authentication is injected.
 */
interface ApiService {
    @POST("api/auth/sms/send")
    suspend fun sendSms(@Body request: SendSmsRequest): SendSmsResponse

    @POST("api/auth/sms/login")
    suspend fun login(@Body request: LoginRequest): AuthResponse

    @GET("api/auth/pnvs/sdk-info")
    suspend fun pnvsSdkInfo(@Query("platform") platform: String): PnvsSdkInfoResponse

    @GET("api/legal-links")
    suspend fun legalLinks(): LegalLinks

    @POST("api/feedback")
    suspend fun submitFeedback(@Body request: FeedbackRequest): OkResponse

    @POST("api/auth/pnvs/login")
    suspend fun pnvsLogin(@Body request: PnvsLoginRequest): AuthResponse

    @POST("api/auth/refresh")
    suspend fun refresh(@Body request: RefreshRequest): TokenResponse

    @POST("api/auth/logout")
    suspend fun logout(@Tag fence: SessionFence): OkResponse

    @POST("api/account/phone/current/code")
    suspend fun sendCurrentPhoneCode(): SendSmsResponse

    @POST("api/account/phone/current")
    suspend fun verifyCurrentPhone(@Body request: VerifyCurrentPhoneRequest): PhoneChangeProofResponse

    @POST("api/account/phone/code")
    suspend fun sendPhoneCode(@Body request: SendNewPhoneCodeRequest): SendSmsResponse

    @POST("api/account/phone")
    suspend fun changePhone(@Body request: ChangePhoneRequest): PatchMeResponse

    @POST("api/account/deletion")
    suspend fun deleteAccount(@Body request: DeleteAccountRequest, @Tag fence: SessionFence): OkResponse

    @PUT("api/push/device")
    suspend fun registerPushDevice(@Body request: RegisterPushRequest, @Tag fence: SessionFence): OkResponse

    @POST("api/push/device/unregister")
    suspend fun unregisterPushDevice(@Body request: UnregisterPushRequest, @Tag fence: SessionFence): OkResponse

    @GET("api/me")
    suspend fun me(): MeResponse

    @PATCH("api/me")
    suspend fun patchMe(@Body request: PatchMeRequest, @Tag fence: SessionFence): PatchMeResponse

    @GET("api/couple-space")
    suspend fun coupleSpace(): CoupleSpace

    @PATCH("api/couple-space")
    suspend fun updateCoupleSpace(@Body request: UpdateCoupleSpaceRequest): CoupleSpace

    @POST("api/onboarding")
    suspend fun onboarding(@Body request: OnboardingRequest): OnboardingResponse

    @GET("api/users/lookup")
    suspend fun lookupUser(@Query("phone") phone: String): UserLookupResponse

    @POST("api/couple-binds")
    suspend fun createBind(@Body request: CreateBindRequest): BindRequestDto

    @GET("api/couple-binds/pending")
    suspend fun pendingBinds(): PendingBindsResponse

    @POST("api/couple-binds/{id}/accept")
    suspend fun acceptBind(@Path("id") id: String): AcceptBindResponse

    @POST("api/couple-binds/{id}/reject")
    suspend fun rejectBind(@Path("id") id: String): OkResponse

    @POST("api/couple-binds/{id}/cancel")
    suspend fun cancelBind(@Path("id") id: String): OkResponse

    @PATCH("api/couple-link")
    suspend fun updateCoupleLink(@Body request: UpdateCoupleLinkRequest): CoupleLinkResponse

    @GET("api/bootstrap")
    suspend fun bootstrap(): BootstrapResponse

    @GET("api/daily-quote")
    suspend fun dailyQuote(): DailyQuote

    @POST("api/media-assets/token")
    suspend fun assetToken(@Body request: TokenAssetRequest, @Tag fence: SessionFence): TokenAssetResponse

    @POST("api/media-assets/complete")
    suspend fun completeAsset(@Body request: AssetRequest, @Tag fence: SessionFence): CompleteAssetResponse

    @POST("api/media-assets/{assetId}/sign")
    suspend fun signAsset(
        @Path("assetId") assetId: String,
        @Body request: SignAssetRequest = SignAssetRequest(),
    ): SignAssetResponse

    @GET("api/media")
    suspend fun media(
        @Query("cursor") cursor: String? = null,
        @Query("limit") limit: Int = 30,
        @Query("year") year: Int? = null,
    ): ItemPage<MediaItem>

    @GET("api/media/years")
    suspend fun mediaYears(): MediaYearsResponse

    @GET("api/media/same-day")
    suspend fun mediaSameDay(@Query("date") date: String): SameDayMediaPage

    @GET("api/media/unread-summary")
    suspend fun mediaUnreadSummary(): MediaUnreadSummary

    @GET("api/media/unread")
    suspend fun mediaUnread(
        @Query("cursor") cursor: String? = null,
        @Query("limit") limit: Int = 30,
    ): MediaUnreadPage

    @POST("api/media/{id}/read")
    suspend fun markMediaRead(@Path("id") id: String): MediaUnreadSummary

    @POST("api/media/read")
    suspend fun markMediaReadBatch(@Body request: MarkMediaReadRequest): MediaUnreadSummary

    @POST("api/media")
    suspend fun createMedia(
        @Body request: CreateMediaRequest,
        @Header("Idempotency-Key") requestId: String,
        @Tag fence: SessionFence,
    ): MediaItem

    @GET("api/media/{id}")
    suspend fun mediaDetail(@Path("id") id: String): MediaItem

    @PATCH("api/media/{id}")
    suspend fun updateMedia(@Path("id") id: String, @Body request: UpdateMediaRequest, @Tag fence: SessionFence): MediaItem

    @DELETE("api/media/{id}")
    suspend fun deleteMedia(@Path("id") id: String, @Tag fence: SessionFence): OkResponse

    @POST("api/anniversaries")
    suspend fun createAnniversary(@Body request: CreateAnniversaryRequest): Anniversary

    @GET("api/anniversaries")
    suspend fun anniversaries(): ItemPage<Anniversary>

    @GET("api/anniversaries/{id}")
    suspend fun anniversaryDetail(@Path("id") id: String): Anniversary

    @PATCH("api/anniversaries/{id}")
    suspend fun updateAnniversary(
        @Path("id") id: String,
        @Body request: UpdateAnniversaryRequest,
    ): Anniversary

    @DELETE("api/anniversaries/{id}")
    suspend fun deleteAnniversary(@Path("id") id: String): OkResponse

    @POST("api/letters")
    suspend fun createLetter(@Body request: CreateLetterRequest): Letter

    @GET("api/letters")
    suspend fun letters(@Query("filter") filter: String = "all"): ItemPage<Letter>

    @GET("api/letters/unread-summary")
    suspend fun letterUnreadSummary(): LetterUnreadSummary

    @GET("api/letters/{id}")
    suspend fun letterDetail(@Path("id") id: String): Letter

    @POST("api/letters/{id}/open")
    suspend fun openLetter(@Path("id") id: String): Letter

    @retrofit2.http.PUT("api/letters/{id}")
    suspend fun updateLetter(@Path("id") id: String, @Body request: CreateLetterRequest): Letter

    @DELETE("api/letters/{id}")
    suspend fun deleteLetter(@Path("id") id: String): OkResponse

    @POST("api/couple-space/unbinding")
    suspend fun requestUnbinding(@Body request: CreateUnbindingRequest): UnbindingRequest

    @POST("api/couple-space/unbinding/{id}/confirm")
    suspend fun confirmUnbinding(@Path("id") id: String): OkResponse

    @POST("api/couple-space/unbinding/{id}/cancel")
    suspend fun cancelUnbinding(@Path("id") id: String): OkResponse

    @GET("api/activity")
    suspend fun partnerActivity(
        @Query("unreadOnly") unreadOnly: Boolean = true,
        @Query("limit") limit: Int = 20,
    ): PartnerActivityPage

    @POST("api/activity/read")
    suspend fun markActivityRead(@Body request: MarkActivityReadRequest): MarkActivityReadResponse

    @GET("api/outing-place-categories")
    suspend fun outingPlaceCategories(): OutingPlaceCategoriesResponse

    @GET("api/outing-cities")
    suspend fun outingCities(): OutingCitiesResponse

    @GET("api/outing-places")
    suspend fun outingPlaces(): OutingPlacesResponse

    @GET("api/outings/visited-places")
    suspend fun visitedOutingPlaces(): VisitedOutingPlacesResponse

    @GET("api/outings/favorite-places")
    suspend fun favoriteOutingPlaces(): FavoritePlacesResponse

    @POST("api/outings/favorite-places")
    suspend fun favoriteOutingPlace(@Body request: FavoritePlaceRequest): OkResponse

    @DELETE("api/outings/favorite-places/{id}")
    suspend fun unfavoriteOutingPlace(@Path("id") id: String): OkResponse

    @GET("api/outings/current")
    suspend fun currentOuting(): CurrentOutingResponse

    @GET("api/outings/pending")
    suspend fun pendingOutings(): OutingPendingList

    @GET("api/outings/history")
    suspend fun outingHistory(): OutingHistoryResponse

    @GET("api/outings/pending-memories")
    suspend fun pendingOutingMemories(): PendingOutingList

    @POST("api/outings/here")
    suspend fun describeHere(@Body request: DescribeHereRequest): HereAddress

    @POST("api/outings")
    suspend fun createOuting(@Body request: CreateOutingRequest): OutingInvite

    @POST("api/outings/{id}/cancel")
    suspend fun cancelOuting(@Path("id") id: String): OkResponse

    @POST("api/outings/{id}/accept")
    suspend fun acceptOuting(@Path("id") id: String): OutingInvite

    @POST("api/outings/{id}/decline")
    suspend fun declineOuting(@Path("id") id: String): OkResponse

    @POST("api/outings/{id}/complete")
    suspend fun completeOuting(@Path("id") id: String): OutingCompleteResult

    @POST("api/outings/{id}/memory")
    suspend fun makeupOutingMemory(@Path("id") id: String): PendingOutingMemory

    @DELETE("api/outings/{id}")
    suspend fun abandonOuting(@Path("id") id: String): OkResponse
}

interface RefreshApi {
    @POST("api/auth/refresh")
    suspend fun refresh(@Body request: RefreshRequest): TokenResponse
}
