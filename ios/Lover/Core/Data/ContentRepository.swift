import Foundation

extension AppRepository {
    func loadSecondary() async {
        let owner = session.generation
        await refreshMedia(year: mediaYear)
        guard session.generation == owner, !Task.isCancelled else { return }
        await refreshMediaYears()
        guard session.generation == owner, !Task.isCancelled else { return }
        await refreshMediaUnread()
        guard session.generation == owner, !Task.isCancelled else { return }
        await refreshLetterUnread()
        guard session.generation == owner, !Task.isCancelled else { return }
        if let page = try? await api.anniversaries() {
            session.anniversaries = page.items
        }
        guard session.generation == owner, !Task.isCancelled else { return }
        if let page = try? await api.letters(filter: letterHistoryFilter) {
            session.letters = page.items
        }
        guard session.generation == owner, !Task.isCancelled else { return }
        await refreshOutingState()
    }

    func refreshMedia(year: Int? = nil) async {
        mediaYear = year
        mediaRequestEpoch += 1
        loadingMore = false
        mediaCursor = nil
        mediaHasMore = false
        let requestEpoch = mediaRequestEpoch
        let requestUserId = session.user?.id
        mediaLoading = true
        mediaLoadError = nil
        defer {
            if mediaRequestEpoch == requestEpoch {
                mediaLoading = false
            }
        }
        do {
            let page = try await api.media(cursor: nil, year: year)
            guard mediaRequestEpoch == requestEpoch, mediaYear == year,
                  session.accessToken != nil, session.user?.id == requestUserId else { return }
            let signed = await signCovers(page.items)
            guard mediaRequestEpoch == requestEpoch, mediaYear == year,
                  session.accessToken != nil, session.user?.id == requestUserId else { return }
            session.media = signed.sorted { lhs, rhs in
                if lhs.mediaDate != rhs.mediaDate { return lhs.mediaDate > rhs.mediaDate }
                return lhs.createdAt > rhs.createdAt
            }
            mediaCursor = page.nextCursor
            mediaHasMore = page.nextCursor != nil && !signed.isEmpty
            mediaLoading = false
            if session.linked { await refreshOutingState() }
        } catch {
            if mediaRequestEpoch == requestEpoch {
                mediaLoadError = (error as? BackendError)?.message ?? "时光加载失败，请稍后重试"
            }
        }
    }

    func loadMoreMedia() async {
        guard !mediaLoading, !loadingMore, mediaHasMore, let cursor = mediaCursor else { return }
        loadingMore = true
        let requestEpoch = mediaRequestEpoch
        let requestYear = mediaYear
        let requestUserId = session.user?.id
        defer {
            if mediaRequestEpoch == requestEpoch, session.user?.id == requestUserId {
                loadingMore = false
            }
        }
        do {
            let page = try await api.media(cursor: cursor, year: requestYear)
            guard mediaRequestEpoch == requestEpoch, mediaYear == requestYear,
                  session.accessToken != nil, session.user?.id == requestUserId else { return }
            let signed = await signCovers(page.items)
            guard mediaRequestEpoch == requestEpoch, mediaYear == requestYear,
                  session.accessToken != nil, session.user?.id == requestUserId else { return }
            var seen = Set(session.media.map(\.id))
            let added = signed.filter { seen.insert($0.id).inserted }
            mediaCursor = page.nextCursor
            mediaHasMore = page.nextCursor != nil && page.nextCursor != cursor && !added.isEmpty
            let merged = session.media + added
            session.media = merged.sorted { lhs, rhs in
                if lhs.mediaDate != rhs.mediaDate { return lhs.mediaDate > rhs.mediaDate }
                return lhs.createdAt > rhs.createdAt
            }
        } catch {
            if !Task.isCancelled, mediaRequestEpoch == requestEpoch, session.user?.id == requestUserId {
                notices.error((error as? BackendError)?.message ?? "加载更多失败")
            }
        }
    }

    func refreshMediaYears() async {
        if let result = try? await api.mediaYears() { session.mediaYears = result.years ?? [] }
    }

    func refreshMediaUnread() async {
        guard session.linked else {
            session.mediaUnread = 0
            return
        }
        session.mediaUnread = (try? await api.mediaUnreadSummary())?.count ?? session.mediaUnread
    }

    func refreshLetterUnread() async {
        guard session.linked else {
            session.letterUnread = 0
            return
        }
        session.letterUnread = (try? await api.letterUnreadSummary())?.count ?? session.letterUnread
    }

    func fetchUnreadMedia() async -> [MediaItem] {
        let page = await fetchUnreadMediaPage(cursor: nil)
        return page?.items ?? []
    }

    func fetchUnreadMediaPage(cursor: String?) async -> MediaUnreadPage? {
        guard var page = try? await api.mediaUnread(cursor: cursor) else { return nil }
        session.mediaUnread = page.count ?? session.mediaUnread
        page.items = await signCovers(page.items ?? [])
        return page
    }

    func partnerMediaOnDate(_ date: String) async -> [SameDayMediaHint] {
        guard session.linked else { return [] }
        return (try? await api.mediaSameDay(date: date))?.items ?? []
    }

    func markMediaRead(id: String) async {
        if let summary = try? await api.markMediaRead(id: id) {
            session.mediaUnread = summary.count ?? 0
        }
    }

    func markAllMediaRead() async {
        if let summary = try? await api.markAllMediaRead() {
            session.mediaUnread = summary.count ?? 0
        }
    }

    func ensureOriginals(_ item: MediaItem) async -> MediaItem {
        let owner = session.generation
        var copy = item
        for index in copy.assets.indices {
            guard !Task.isCancelled, session.generation == owner else { return item }
            let part = copy.assets[index]
            if part.type == "video",
               (part.thumbnailUrl?.isEmpty ?? true),
               let thumbnailId = part.thumbnailAssetId,
               !thumbnailId.isEmpty,
               let thumbnail = try? await api.signAsset(id: thumbnailId, variant: "original").url {
                copy.assets[index].thumbnailUrl = thumbnail
            }
            guard !Task.isCancelled, session.generation == owner else { return item }
            if copy.assets[index].url.isEmpty {
                let assetId = copy.assets[index].assetId
                if let url = try? await api.signAsset(id: assetId, variant: "original").url {
                    copy.assets[index].url = url
                }
            }
        }
        return copy
    }

    func addMedia(
        picks: [PickedMedia],
        caption: String,
        date: String,
        expectedUserId: String? = nil,
        draftJob: UUID? = nil,
        onProgress: (@MainActor (Int, Int, Double, String) -> Void)? = nil
    ) async throws {
        guard !picks.isEmpty else { throw BackendError(code: "EMPTY", message: "请选择至少一张照片或视频") }
        var assets: [CreateAssetBody] = []
        for (index, pick) in picks.enumerated() {
            try Task.checkCancellation()
            if let expectedUserId, session.user?.id != expectedUserId {
                throw CancellationError()
            }
            onProgress?(index, picks.count, 0, "正在存下")
            assets.append(try await uploadPart(pick) { fraction in
                onProgress?(index, picks.count, fraction, "正在存下")
            })
            onProgress?(index + 1, picks.count, 1, "正在存下")
        }
        try Task.checkCancellation()
        if let expectedUserId, session.user?.id != expectedUserId { throw CancellationError() }
        _ = try await api.createMedia(CreateMediaBody(caption: caption.trimmingCharacters(in: .whitespacesAndNewlines), mediaDate: date, assets: assets))
        // 创建成功即结束草稿，不能等列表和所有封面签名完成后才清理。
        if let draftJob {
            await TimelineDraftStore.shared.release(userId: expectedUserId ?? "local", jobId: draftJob)
            try Task.checkCancellation()
        }
        await refreshMedia(year: mediaYear)
    }

    func enqueueMedia(id: UUID = UUID(), picks: [PickedMedia], caption: String, date: String) {
        guard let first = picks.first else {
            notices.error("请选择至少一张照片或视频")
            return
        }
        let job = PendingMediaUpload(
            id: id,
            caption: caption.trimmingCharacters(in: .whitespacesAndNewlines),
            mediaDate: date,
            previewData: first.thumbnailJPEG ?? Data(),
            assetCount: picks.count,
            picks: picks,
            completed: 0,
            total: picks.count,
            phase: "正在存下"
        )
        pendingMediaUploads.insert(job, at: 0)
        startMediaUpload(job.id)
    }

    func retryMediaUpload(id: UUID) {
        guard let index = pendingMediaUploads.firstIndex(where: { $0.id == id && $0.failed }) else { return }
        pendingMediaUploads[index].failed = false
        pendingMediaUploads[index].errorText = ""
        pendingMediaUploads[index].phase = "正在存下"
        pendingMediaUploads[index].completed = 0
        pendingMediaUploads[index].fileFraction = 0
        startMediaUpload(id)
    }

    func abandonMediaUpload(id: UUID) {
        mediaUploadTasks[id]?.cancel()
        mediaUploadTasks[id] = nil
        let userId = session.user?.id ?? "local"
        Task { await TimelineDraftStore.shared.release(userId: userId, jobId: id) }
        pendingMediaUploads.removeAll { $0.id == id }
    }

    private func startMediaUpload(_ id: UUID) {
        if mediaUploadTasks[id] != nil { return }
        guard let job = pendingMediaUploads.first(where: { $0.id == id }) else { return }
        let picks = job.picks
        let caption = job.caption
        let date = job.mediaDate
        let expectedUserId = session.user?.id
        let task = Task {
            defer { mediaUploadTasks.removeValue(forKey: id) }
            do {
                try await addMedia(
                    picks: picks,
                    caption: caption,
                    date: date,
                    expectedUserId: expectedUserId,
                    draftJob: id
                ) { completed, total, fraction, phase in
                    guard let index = self.pendingMediaUploads.firstIndex(where: { $0.id == id && !$0.failed }),
                          completed >= self.pendingMediaUploads[index].completed else { return }
                    self.pendingMediaUploads[index].completed = completed
                    self.pendingMediaUploads[index].total = total
                    self.pendingMediaUploads[index].fileFraction = fraction
                    self.pendingMediaUploads[index].phase = phase
                    self.pendingMediaUploads[index].failed = false
                }
                guard pendingMediaUploads.contains(where: { $0.id == id }) else { return }
                pendingMediaUploads.removeAll { $0.id == id }
                notices.success("已保存")
            } catch is CancellationError {
                return
            } catch {
                guard let index = pendingMediaUploads.firstIndex(where: { $0.id == id }) else { return }
                let message = (error as? BackendError)?.message ?? "上传失败"
                pendingMediaUploads[index].failed = true
                pendingMediaUploads[index].phase = "没有存下"
                pendingMediaUploads[index].errorText = message
                notices.error(message)
            }
        }
        mediaUploadTasks[id] = task
    }

    func saveMedia(
        id: String?,
        caption: String,
        date: String,
        cells: [MediaDraftCell],
        canEditAssets: Bool = true,
        onProgress: (@MainActor (Double) -> Void)? = nil
    ) async throws {
        if id == nil {
            let picks = cells.compactMap { cell -> PickedMedia? in
                if case .local(let pick) = cell { return pick }
                return nil
            }
            try await addMedia(picks: picks, caption: caption, date: date)
            return
        }
        if cells.isEmpty {
            throw BackendError(code: "EMPTY", message: "请至少保留一项照片或视频")
        }
        var order: [AssetOrderBody]? = nil
        if canEditAssets {
            order = []
            let locals = cells.compactMap { cell -> PickedMedia? in
                if case .local(let pick) = cell { return pick }
                return nil
            }
            var uploadedCount = 0
            if !locals.isEmpty { onProgress?(0) }
            for cell in cells {
                switch cell {
                case .remote(let part):
                    guard !part.id.isEmpty else {
                        throw BackendError(code: "INCOMPLETE", message: "媒体信息不完整，请重新加载")
                    }
                    order?.append(AssetOrderBody(partId: part.id, type: nil, assetId: nil, thumbnailAssetId: nil))
                case .local(let pick):
                    let uploaded = try await uploadPart(pick) { fraction in
                        let total = max(locals.count, 1)
                        onProgress?(min(max((Double(uploadedCount) + fraction) / Double(total), 0), 1))
                    }
                    uploadedCount += 1
                    onProgress?(Double(uploadedCount) / Double(max(locals.count, 1)))
                    order?.append(AssetOrderBody(partId: nil, type: uploaded.type, assetId: uploaded.assetId, thumbnailAssetId: uploaded.thumbnailAssetId))
                }
            }
            if order?.isEmpty == true {
                throw BackendError(code: "EMPTY", message: "请至少保留一项照片或视频")
            }
        }
        onProgress?(1)
        let updated = try await api.updateMedia(
            id: id ?? "",
            body: UpdateMediaBody(
                caption: caption.trimmingCharacters(in: .whitespacesAndNewlines),
                mediaDate: canEditAssets ? date : nil,
                assetOrder: order
            )
        )
        let signed = await signCovers([updated]).first ?? updated
        if let index = session.media.firstIndex(where: { $0.id == signed.id }) {
            session.media[index] = signed
        }
        await refreshMedia(year: mediaYear)
    }

    /// 编辑保存立刻返回。详情页先展示本地结果，上传和同步在后台继续。
    func startMediaEdit(
        preview: MediaItem,
        caption: String,
        date: String,
        cells: [MediaDraftCell],
        canEditAssets: Bool
    ) {
        if let pending = pendingMediaEdit {
            notices.error(pending.failed ? "请先重试保存" : "这段时光正在保存")
            return
        }
        pendingMediaEdit = PendingMediaEdit(
            mediaId: preview.id,
            preview: preview,
            caption: caption,
            date: date,
            cells: cells,
            canEditAssets: canEditAssets
        )
        runMediaEdit()
    }

    func retryMediaEdit(mediaId: String) {
        guard pendingMediaEdit?.mediaId == mediaId, pendingMediaEdit?.failed == true else { return }
        pendingMediaEdit?.failed = false
        pendingMediaEdit?.errorText = ""
        pendingMediaEdit?.progress = 0
        runMediaEdit()
    }

    private func runMediaEdit() {
        guard let task = pendingMediaEdit else { return }
        mediaEditTask?.cancel()
        let owner = session.generation
        mediaEditTask = Task { [weak self] in
            guard let self else { return }
            do {
                try await self.saveMedia(
                    id: task.mediaId,
                    caption: task.caption,
                    date: task.date,
                    cells: task.cells,
                    canEditAssets: task.canEditAssets,
                    onProgress: { progress in
                        guard self.pendingMediaEdit?.mediaId == task.mediaId else { return }
                        self.pendingMediaEdit?.progress = progress
                    }
                )
                guard self.session.generation == owner, !Task.isCancelled else { return }
                let latest = self.session.media.first(where: { $0.id == task.mediaId })
                let fresh = latest == nil ? nil : await self.ensureOriginals(latest!)
                guard self.session.generation == owner, !Task.isCancelled else { return }
                self.mediaEditSaved = fresh ?? latest
                self.pendingMediaEdit = nil
                self.mediaEditTask = nil
                self.notices.success("已保存")
            } catch is CancellationError {
                return
            } catch {
                guard self.session.generation == owner else { return }
                self.pendingMediaEdit?.failed = true
                self.pendingMediaEdit?.errorText = (error as? BackendError)?.message ?? "保存失败，请重试"
                self.mediaEditTask = nil
            }
        }
    }

    func mediaEditPreview(existing: MediaItem, caption: String, date: String, cells: [MediaDraftCell]) -> MediaItem {
        var assets: [MediaAssetPart] = []
        for (index, cell) in cells.enumerated() {
            switch cell {
            case .remote(var part):
                part.sortOrder = index
                if part.url.isEmpty, let preview = part.previewURL {
                    part.url = preview
                }
                assets.append(part)
            case .local(let pick):
                let urls = localPreviewURLs(pick)
                assets.append(MediaAssetPart(
                    id: "local-\(pick.id.uuidString)",
                    type: pick.isVideo ? "video" : "image",
                    assetId: "local-\(pick.id.uuidString)",
                    sortOrder: index,
                    url: urls.original,
                    thumbnailUrl: urls.thumb
                ))
            }
        }
        return existing.previewCopy(
            caption: caption.trimmingCharacters(in: .whitespacesAndNewlines),
            mediaDate: date,
            assets: assets
        )
    }

    private func localPreviewURLs(_ pick: PickedMedia) -> (original: String, thumb: String?) {
        var original = ""
        if case .file(let file) = pick.payload {
            original = file.url.absoluteString
        }
        var thumb: String?
        if let data = pick.thumbnailJPEG, !data.isEmpty {
            let url = FileManager.default.temporaryDirectory
                .appendingPathComponent("media-edit-\(pick.id.uuidString).jpg")
            try? data.write(to: url, options: .atomic)
            thumb = url.absoluteString
            if original.isEmpty { original = thumb ?? "" }
        } else if !pick.isVideo, original.isEmpty, case .bytes(let data) = pick.payload, !data.isEmpty {
            let url = FileManager.default.temporaryDirectory
                .appendingPathComponent("media-edit-\(pick.id.uuidString).jpg")
            try? data.write(to: url, options: .atomic)
            original = url.absoluteString
            thumb = original
        }
        if thumb == nil, !original.isEmpty { thumb = original }
        return (original, thumb)
    }

    func updateMedia(id: String, caption: String, date: String, picks: [PickedMedia]) async throws {
        var order = (session.media.first { $0.id == id }?.assets ?? [])
            .sorted { $0.sortOrder < $1.sortOrder }
            .filter { !$0.id.isEmpty }
            .map { AssetOrderBody(partId: $0.id, type: nil, assetId: nil, thumbnailAssetId: nil) }
        for pick in picks {
            let uploaded = try await uploadPart(pick)
            order.append(AssetOrderBody(partId: nil, type: uploaded.type, assetId: uploaded.assetId, thumbnailAssetId: uploaded.thumbnailAssetId))
        }
        _ = try await api.updateMedia(
            id: id,
            body: UpdateMediaBody(caption: caption.trimmingCharacters(in: .whitespacesAndNewlines), mediaDate: date, assetOrder: order.isEmpty ? nil : order)
        )
        await refreshMedia(year: mediaYear)
    }

    func deleteMedia(id: String) async throws {
        try await api.deleteMedia(id: id)
        session.media.removeAll { $0.id == id }
        await refreshMedia(year: mediaYear)
    }

    func addAnniversary(title: String, date: String, type: String) async throws {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw BackendError(code: "EMPTY", message: "请填写纪念日名称") }
        let created = try await api.createAnniversary(AnniversaryBody(title: trimmed, date: date, type: type))
        if let page = try? await api.anniversaries() {
            session.anniversaries = page.items
        } else {
            session.anniversaries.insert(created, at: 0)
        }
    }

    func updateAnniversary(id: String, title: String, date: String, type: String) async throws {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw BackendError(code: "EMPTY", message: "请填写纪念日名称") }
        let updated = try await api.updateAnniversary(id: id, body: AnniversaryBody(title: trimmed, date: date, type: type))
        if let page = try? await api.anniversaries() {
            session.anniversaries = page.items
        } else if let index = session.anniversaries.firstIndex(where: { $0.id == id }) {
            session.anniversaries[index] = updated
        }
    }

    func deleteAnniversary(id: String) async throws {
        try await api.deleteAnniversary(id: id)
        session.anniversaries.removeAll { $0.id == id }
    }

    func anniversaryCoverURL(assetId: String) async -> String? {
        guard !assetId.isEmpty else { return nil }
        return try? await api.signAsset(id: assetId, variant: "original").url
    }

    func addLetter(title: String, content: String, type: String, unlockDate: String?, unlockOnBind: Bool) async throws {
        let unlockAt: String? = (type == "capsule" && !unlockOnBind) ? unlockDate.map(localMidnightISO) : nil
        _ = try await api.createLetter(LetterBody(
            title: title.trimmingCharacters(in: .whitespacesAndNewlines),
            content: content.trimmingCharacters(in: .whitespacesAndNewlines),
            type: type,
            unlockAt: unlockAt,
            unlockOnPartnerBind: type == "capsule" && unlockOnBind
        ))
        session.letters = (try? await api.letters(filter: letterHistoryFilter))?.items ?? session.letters
        await refreshLetterUnread()
    }

    func refreshLetters(filter: String) async throws {
        let page = try await api.letters(filter: filter)
        letterHistoryFilter = filter
        session.letters = page.items
    }

    func openLetter(id: String) async throws -> Letter {
        let opened = try await api.openLetter(id: id)
        if let index = session.letters.firstIndex(where: { $0.id == id }) {
            session.letters[index] = opened
        }
        await refreshLetterUnread()
        return opened
    }

    func deleteLetter(id: String) async throws {
        try await api.deleteLetter(id: id)
        session.letters.removeAll { $0.id == id }
        await refreshLetterUnread()
    }

    func logout() async {
        let owner = session.generation
        resetMediaSession()
        await unregisterPushQuietly()
        guard owner == session.generation else { return }
        _ = try? await api.logout()
        if owner == session.generation { session.clearSession() }
    }

    func resetMediaSession() {
        let ids = pendingMediaUploads.map(\.id)
        if !ids.isEmpty { Task { await TimelineDraftStore.shared.markIdle(ids) } }
        mediaUploadTasks.values.forEach { $0.cancel() }
        mediaUploadTasks.removeAll()
        pendingMediaUploads.removeAll()
        mediaEditTask?.cancel()
        mediaEditTask = nil
        pendingMediaEdit = nil
        mediaEditSaved = nil
        mediaRequestEpoch += 1
        mediaLoading = false
        loadingMore = false
        mediaCursor = nil
        mediaHasMore = false
        mediaYear = nil
        letterHistoryFilter = "all"
    }

    func sendCurrentPhoneCode() async throws -> SendSmsResponse {
        try await api.sendCurrentPhoneCode()
    }

    func verifyCurrentPhone(code: String) async throws -> String {
        try await api.verifyCurrentPhone(code: code)
    }

    func sendPhoneCode(phone: String, proof: String) async throws -> SendSmsResponse {
        try await api.sendPhoneCode(phone: phone, proof: proof)
    }

    func changePhone(phone: String, code: String, proof: String) async throws {
        session.user = try await api.changePhone(phone: phone, code: code, proof: proof)
        try await refreshHomeEssentials(fetchMe: true)
    }

    func deleteAccount() async throws {
        let owner = session.generation
        await unregisterPushQuietly()
        guard owner == session.generation else { throw CancellationError() }
        try await api.deleteAccount()
        session.clearSession()
    }

    func requestBind(phone: String) async throws {
        let created = try await api.createBind(phone: phone)
        session.outgoingBind = created
        try await refreshHomeEssentials(fetchMe: true)
    }

    func lookupUser(phone: String) async throws -> UserLookupResponse {
        try await api.lookupUser(phone: phone.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    func acceptBind(id: String) async throws {
        let result = try await api.acceptBind(id: id)
        session.linked = true
        session.coupleLinkId = result.coupleLinkId
        session.loverSpaceId = result.loverSpaceId ?? session.loverSpaceId
        session.needsTogetherDate = result.needsTogetherDate ?? true
        try await refreshHomeEssentials(fetchMe: true)
    }

    func rejectBind(id: String) async throws {
        try await api.rejectBind(id: id)
        try await refreshHomeEssentials(fetchMe: true)
    }

    func cancelBind(id: String) async throws {
        try await api.cancelBind(id: id)
        session.outgoingBind = nil
        try await refreshHomeEssentials(fetchMe: true)
    }

    func updateTogetherDate(_ date: String?) async throws {
        try await api.updateCoupleLink(name: nil, togetherDate: date)
        try await refreshHomeEssentials(fetchMe: false)
    }

    func updateSpaceName(_ name: String) async throws {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw BackendError(code: "EMPTY", message: "请填写空间名称") }
        if session.linked {
            try await api.updateCoupleLink(name: trimmed, togetherDate: nil)
        } else {
            try await api.updateCoupleSpace(name: trimmed)
        }
        try await refreshHomeEssentials(fetchMe: false)
    }

    func updateAvatar(data: Data) async throws {
        let assetId = try await uploadImage(data, filename: "avatar.jpg", purpose: "avatar")
        let me = try await api.patchMe(PatchMeBody(avatarAssetId: assetId, coupleCoverAssetId: nil, clearCoupleCover: nil))
        session.user = me.user
    }

    func updateCoupleCover(data: Data?, clear: Bool) async throws {
        if clear {
            let me = try await api.patchMe(PatchMeBody(avatarAssetId: nil, coupleCoverAssetId: nil, clearCoupleCover: true))
            session.user = me.user
        } else if let data {
            let assetId = try await uploadImage(data, filename: "cover.jpg", purpose: "cover")
            let me = try await api.patchMe(PatchMeBody(avatarAssetId: nil, coupleCoverAssetId: assetId, clearCoupleCover: nil))
            session.user = me.user
        }
        try await refreshHomeEssentials(fetchMe: false)
    }

    func requestUnbinding(reason: String?) async throws {
        guard RelationshipMessage.isValid(reason ?? "") else {
            throw BackendError(code: "INVALID_INPUT", message: "留言不能超过 300 字")
        }
        _ = try await api.requestUnbinding(reason: reason)
        try await refreshHomeEssentials(fetchMe: false)
    }

    func confirmUnbinding(id: String) async throws {
        try await api.confirmUnbinding(id: id)
        try await refreshHomeEssentials(fetchMe: true)
    }

    func cancelUnbinding(id: String) async throws {
        try await api.cancelUnbinding(id: id)
        try await refreshHomeEssentials(fetchMe: false)
    }

    func refreshOutingState() async {
        guard session.linked else {
            session.currentOuting = nil
            session.pendingOutingMemories = []
            session.pendingOutings = []
            return
        }
        if let page = try? await api.currentOuting() {
            session.currentOuting = page.invite
        }
        if let page = try? await api.pendingOutingMemories() {
            session.pendingOutingMemories = page.items ?? []
        }
        if let page = try? await api.pendingOutings() {
            session.pendingOutings = page.items ?? []
        }
    }

    func completeOuting(id: String) async throws -> OutingCompleteResult {
        let done = try await api.completeOuting(id: id)
        await refreshOutingState()
        await refreshMedia(year: mediaYear)
        return done
    }

    /// 打开补记页前调用：为已完成邀约创建/复用补记草稿。
    func makeupOutingMemory(id: String) async throws -> PendingOutingMemory {
        try await api.makeupOutingMemory(id: id)
    }

    /// 记录页整卡点击已发布时光时按 id 拉取详情（对齐安卓 onOpenMemory）。
    func mediaDetail(id: String) async throws -> MediaItem {
        try await api.mediaDetail(id: id)
    }

    /// 补记页加载已有草稿媒体并签名缩略图，供 MediaDraftGrid 显示/删除/混排（对齐安卓 OutingMemoryScreen.loadMedia）。
    func outingMemoryMedia(id: String) async throws -> MediaItem {
        let item = try await api.mediaDetail(id: id)
        guard item.id == id, item.hasCompleteAssetList else {
            throw BackendError(code: "INCOMPLETE", message: "草稿信息不完整，请重新加载")
        }
        return await signCovers([item]).first ?? item
    }

    func favoriteOutingPlaces() async throws -> [OutingPlaceDTO] {
        try await api.favoriteOutingPlaces().items
    }

    func favoriteOutingPlace(placeId: String) async throws {
        try await api.favoriteOutingPlace(placeId: placeId)
    }

    func unfavoriteOutingPlace(placeId: String) async throws {
        try await api.unfavoriteOutingPlace(placeId: placeId)
    }

    private func signCovers(_ items: [MediaItem]) async -> [MediaItem] {
        let owner = session.generation
        var copy = items
        for index in copy.indices {
            let visible = copy[index].assets
                .sorted { $0.sortOrder < $1.sortOrder }
                .prefix(5)
            for part in visible {
                guard !Task.isCancelled, session.generation == owner else { return items }
                let thumbnailId = part.type == "video" ? (part.thumbnailAssetId ?? "") : part.assetId
                guard !thumbnailId.isEmpty else { continue }
                var url = try? await api.signAsset(
                    id: thumbnailId,
                    variant: part.type == "video" ? "original" : "thumb"
                ).url
                if url == nil, part.type != "video", !Task.isCancelled, session.generation == owner {
                    url = try? await api.signAsset(id: part.assetId, variant: "original").url
                }
                if let url,
                   let partIndex = copy[index].assets.firstIndex(where: {
                       (!$0.id.isEmpty && $0.id == part.id) || $0.assetId == part.assetId
                   }) {
                    copy[index].assets[partIndex].thumbnailUrl = url
                }
            }
        }
        return copy
    }

    private func uploadPart(
        _ pick: PickedMedia,
        onFraction: (@MainActor @Sendable (Double) -> Void)? = nil
    ) async throws -> CreateAssetBody {
        let owner = session.generation
        if let message = TimelineDraftStore.sizeProblem(pick) {
            throw BackendError(code: "SIZE", message: message)
        }
        var thumbId: String?
        if pick.isVideo {
            var thumbnail = pick.thumbnailJPEG
            if thumbnail == nil, case .file(let file) = pick.payload {
                thumbnail = await GalleryFile.videoMetadata(url: file.url).thumbnail
            }
            guard let jpeg = thumbnail else {
                throw BackendError(code: "PREVIEW", message: "无法生成视频封面，请重新选择")
            }
            guard owner == session.generation else { throw CancellationError() }
            thumbId = try await uploadImage(jpeg, filename: "thumb.jpg", purpose: "media")
        }
        guard owner == session.generation else { throw CancellationError() }
        let assetId = try await uploadBytes(
            pick.payload,
            filename: pick.filename,
            mime: pick.mime,
            purpose: "media",
            onFraction: onFraction
        )
        return CreateAssetBody(type: pick.isVideo ? "video" : "image", assetId: assetId, thumbnailAssetId: thumbId)
    }

    private func uploadImage(_ data: Data, filename: String, purpose: String) async throws -> String {
        try await uploadBytes(.bytes(data), filename: filename, mime: "image/jpeg", purpose: purpose)
    }

    private func uploadBytes(
        _ data: MediaPayload,
        filename: String,
        mime: String,
        purpose: String,
        onFraction: (@MainActor @Sendable (Double) -> Void)? = nil
    ) async throws -> String {
        try Task.checkCancellation()
        let grant = try await api.assetToken(fileName: filename, mimeType: mime, sizeBytes: data.count, purpose: purpose)
        try await api.upload(grant: grant, data: data, fileName: filename, mime: mime, onFraction: onFraction)
        try Task.checkCancellation()
        try await api.completeAsset(id: grant.assetId)
        return grant.assetId
    }
}
