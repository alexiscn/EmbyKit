//
//  EmbyClient.swift
//  
//
//  Created by alexis on 2022/3/18.
//

import Foundation
import Just

/// Common emby items list completion handler.
public typealias EmbyListCompletion = (Result<ListItemResponse, Error>) -> Void

/// Common emby item array completion handler.
public typealias EmbyItemsCompletion = (Result<[EmbyItem], Error>) -> Void

/// EmbyClient
///
/// in your AppDelegate.swift configure EmbyKit using following code
/// `EmbyClient.configure(client: "emby", appVersion: "1.1.0", deviceId: "deviceId", deviceName: "Demo Device")`
///
/// create EmbyClient instance
/// `let client = EmbyClient(baseURL: URL(string: "http://example.com:8096")!)`
///
/// ```
public class EmbyClient: @unchecked Sendable {
    
    private static var hasConfigured = false
    private static var client = ""
    private static var appVersion = ""
    private static var deviceId = ""
    private static var deviceName = ""
    
    public var isJellyfin = false
    
    /// Emby server base url. MUST contains port
    public var baseURL: URL
    
    /// Currtent login user identifier
    public var userId = ""
    
    /// Additional identifier.
    public var additionalIdentifier = ""
    
    /// Called when access token is invalid
    public var accessTokenInvalidHandler: (@Sendable () -> Void)?
    
    /// Access token of current
    public var accessToken: String? = nil {
        didSet {
            configureAuthorizationHeader()
        }
    }
    
    /// HTTP Header to authorize with Emby server
    public var authorizationHeader: String = ""
    
    /// HTTP Header Key to authorize with Emby/Jellyfin server. For Emby the value is "X-Emby-Authorization", for Jellyfin the value is "Authorization"
    public var HTTPAuthorizationHeaderKey: String {
        isJellyfin ? "Authorization": "X-Emby-Authorization"
    }
    
    /// Client/Version
    public var userAgent: String = ""
    
    /// Create EmbyClient instance with server base url. Please call `EmbyClient.configure` before create embyclient.
    /// - Parameters:
    ///   - baseURL: server base url, should contains port info. such as http://example.com:8096 or https://example.com:443 .
    ///   - userId: userId, can be empty.
    ///   - accessToken: accessToken, can be nil.
    public init(baseURL: URL, userId: String = "", accessToken: String? = nil) {
        self.baseURL = baseURL
        self.userId = userId
        self.accessToken = accessToken
        if !EmbyClient.hasConfigured {
            fatalError("Please configure before using EmbyClient")
        }
        configureAuthorizationHeader()
        userAgent = "\(EmbyClient.client)/\(EmbyClient.appVersion)"
    }
    
    private func configureAuthorizationHeader() {
        let guid = UUID().uuidString
        var list = [String]()
        if isJellyfin {
            list.append("MediaBrowser Client=\"\(EmbyClient.client)\"")
            list.append(String(format: "Device=\"%@\"", EmbyClient.deviceName.urlEncoded))
            list.append(String(format: "DeviceId=\"%@\"", EmbyClient.deviceId))
            list.append("Version=\"\(EmbyClient.appVersion)\"")
            if let accessToken, !accessToken.isEmpty {
                list.append(String(format: "Token=\"%@\"", accessToken))
            }
        } else {
            list.append(String(format: "MediaBrowser Token=%@", accessToken ?? ""))
            list.append(String(format: "Emby UserId=%@", userId.isEmpty ? guid : userId))
            list.append("Client=\(EmbyClient.client)")
            list.append(String(format: "Device=%@", EmbyClient.deviceName.urlEncoded))
            list.append(String(format: "DeviceId=%@", EmbyClient.deviceId))
            list.append("Version=\(EmbyClient.appVersion)")
        }
        authorizationHeader = list.joined(separator: ", ")
    }
    
    /// Setup EmbyClient.
    /// - Parameters:
    ///   - client: app client name.
    ///   - appVersion: app version.
    ///   - deviceId: current device identifier.
    public static func configure(client: String, appVersion: String, deviceId: String, deviceName: String) {
        assert(!client.isEmpty, "client name can not be empty")
        assert(!appVersion.isEmpty, "appVersion can not be empty")
        assert(!deviceId.isEmpty, "deviceId can not be empty")
        assert(!deviceName.isEmpty, "deviceName can not be empty")
        EmbyClient.hasConfigured = true
        EmbyClient.client = client
        EmbyClient.appVersion = appVersion
        EmbyClient.deviceId = deviceId
        EmbyClient.deviceName = deviceName
    }
    
    /// Get Emby server information.
    /// - Parameter completion: Completion callback.
    public func getServerInfo(completion: @escaping (Result<SystemInfo, Error>) -> Void) {
        let url = baseURL.appendingPathComponent("System/Info")
        request(.get, url: url, completion: completion)
    }
    
    /// Valid current server address is accessible.
    /// - Parameters:
    ///   - serverAddress: server address.
    ///   - completion: Completion callback.
    public func validServerAddress(_ serverAddress: String, completion: @escaping (Result<Bool, Error>) -> Void) {
        var headers = ["Content-Type": "application/text"]
        if !userAgent.isEmpty {
            headers["User-Agent"] = userAgent
        }
        let url = serverAddress.appending("/emby/web/manifest.json")
        Just.get(url, headers: headers, timeout: 2, asyncCompletionHandler:  { result in
            DispatchQueue.main.async {
                if let error = result.error {
                    completion(.failure(error))
                } else if result.ok {
                    completion(.success(true))
                } else if let code = result.statusCode {
                    let message = HTTPURLResponse.localizedString(forStatusCode: code)
                    let error = NSError(domain: "", code: code, userInfo: [
                        NSLocalizedFailureErrorKey: message
                    ])
                    completion(.failure(error))
                } else {
                    let error = NSError(domain: "", code: -1, userInfo: [
                        NSLocalizedFailureErrorKey: "unknown error"
                    ])
                    completion(.failure(error))
                }
            }
        })
    }
}

// MARK: - Users
extension EmbyClient {
    
    /// authenticate using username and password
    /// - Parameters:
    ///   - username: username.
    ///   - password: password.
    ///   - completion: completion callback.
    public func authenticate(username: String, password: String, completion: @escaping (Result<AuthenticationResponse, Error>) -> Void) {
        var json: [String: Any] = [:]
        json["Username"] = username
        json["Password"] = password
        json["Pw"] = password
        let url = baseURL.appendingPathComponent("Users/AuthenticateByName")
        request(.post, url: url, json: json, completion: completion)
    }
    
    /// authenticate using username and password
    /// - Parameters:
    ///   - username: username.
    ///   - password: password.
    /// - Returns: `AuthenticationResponse` object.
    public func authenticate(username: String, password: String) async throws -> AuthenticationResponse {
        try await withCheckedThrowingContinuation({ continuation in
            authenticate(username: username, password: password) { result in
                continuation.resume(with: result)
            }
        })
    }
    
    /// Update user password.
    /// - Parameters:
    ///   - currentPassword: current password.
    ///   - newPassword: new password.
    ///   - completion: completion block.
    public func updatePassword(currentPassword: String, newPassword: String, completion: @escaping (Result<Void, Error>) -> Void) {
        let url = baseURL.appendingPathComponent("Users/\(userId)/Password")
        var json: [String: Any] = [:]
        json["CurrentPw"] = currentPassword
        json["NewPw"] = newPassword
        
        var httpheaders = [String: String]()
        httpheaders[HTTPAuthorizationHeaderKey] = authorizationHeader
        if let token = accessToken {
            httpheaders["X-Emby-Token"] = token
        }
        httpheaders["User-Agent"] = userAgent
        
        
        Just.post(url, json: json, headers: httpheaders, asyncCompletionHandler: { result in
            DispatchQueue.main.async {
                if let error = result.error {
                    completion(.failure(error))
                } else {
                    if let text = result.text, !text.isEmpty {
                        completion(.failure(NSError(domain: EmbyClient.client, code: -1, userInfo: [
                            NSLocalizedFailureReasonErrorKey: text,
                            NSLocalizedFailureErrorKey: ""
                        ])))
                    } else {
                        completion(.success(()))
                    }
                }
            }
        })
    }
    
    /// Update user password.
    /// - Parameters:
    ///   - currentPassword: current password.
    ///   - newPassword: new password.
    public func updatePassword(currentPassword: String, newPassword: String) async throws {
        try await withCheckedThrowingContinuation({ continuation in
            updatePassword(currentPassword: currentPassword, newPassword: newPassword) { result in
                continuation.resume(with: result)
            }
        })
    }
    
    /// Get current user information.
    /// - Parameter completion: completion callback.
    public func getUserInfo(completion: @escaping (Result<EmbyUser, Error>) -> Void) {
        let url = baseURL.appendingPathComponent("Users/\(userId)")
        request(.get, url: url, completion: completion)
    }
    
    /// Get current user information.
    /// - Returns: `EmbyUser` object.
    public func getUserInfo() async throws -> EmbyUser {
        try await withCheckedThrowingContinuation({ continuation in
            getUserInfo { result in
                continuation.resume(with: result)
            }
        })
    }
    
    /// Update user configurations.
    /// - Parameters:
    ///   - configuration: configuration.
    ///   - completion: completion callback.
    public func updateUserConfiguration(_ configuration: EmbyUserConfiguration, completion: @escaping (Result<Void, Error>) -> Void) {
        let url = baseURL.appendingPathComponent("Users/\(userId)/Configuration")
        
        var json = [String: Any]()
        
        if let data = try? JSONEncoder().encode(configuration),
            let dict = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            json = dict
        }
        
        var httpheaders = [String: String]()
        httpheaders[HTTPAuthorizationHeaderKey] = authorizationHeader
        if let token = accessToken {
            httpheaders["X-Emby-Token"] = token
        }
        if !userAgent.isEmpty {
            httpheaders["User-Agent"] = userAgent
        }
        Just.post(url, json: json, headers: httpheaders, asyncCompletionHandler: { result in
            DispatchQueue.main.async {
                self.handleVoidResponse(result, treatNonEmptyBodyAsError: true, completion: completion)
            }
        })
    }
    
    /// Get user home views.
    /// - Parameters:
    ///   - params: additional params.
    ///   - completion: completion callback.
    public func getUserHomeViews(params: [String: Any] = [:], completion: @escaping (Result<ItemsResponse, Error>) -> Void) {
        let url = baseURL.appendingPathComponent("Users/\(userId)/Views")
        var parameters = params
        parameters["IncludeExternalContent"] = false
        request(.get, url: url, params: parameters, completion: completion)
    }
    
    /// Get user home views.
    /// - Parameter params: additional params.
    /// - Returns: return home views response.
    public func getUserHomeViews(params: [String: Any]) async throws -> ItemsResponse {
        try await withCheckedThrowingContinuation({ continuation in
            getUserHomeViews(params: params) { result in
                continuation.resume(with: result)
            }
        })
    }
    
    public func getDisplayPreferencesUserStrings(completion: @escaping (Result<EmbyDisplayPreferencesUserSettings, Error>) -> Void) {
        let url = baseURL.appendingPathComponent("DisplayPreferences/usersettings")
        request(.get, url: url, params: ["userId": userId, "client": "emby"], completion: completion)
    }
    
    public func getDisplayPreferencesUserStrings() async throws -> EmbyDisplayPreferencesUserSettings {
        try await withCheckedThrowingContinuation { continuation in
            getDisplayPreferencesUserStrings { result in
                continuation.resume(with: result)
            }
        }
    }
    
    public func getNextUp(completion: @escaping EmbyListCompletion) {
        let url = baseURL.appendingPathComponent("Shows/NextUp")
        var params = [String: Any]()
        params["LegacyNextUp"] = true
        params["Fields"] = "BasicSyncInfo,CanDelete,PrimaryImageAspectRatio,ProductionYear,SeriesInfo,DateCreated"
        params["ImageTypeLimit"] = 1
        params["EnableImageTypes"] = "Primary,Backdrop,Thumb"
        params["UserId"] = userId
        params["Limit"] = 12
        request(.get, url: url, params: params, completion: completion)
    }
    
    public func getNextup() async throws -> ListItemResponse {
        try await withCheckedThrowingContinuation { continuation in
            getNextUp { result in
                continuation.resume(with: result)
            }
        }
    }
    
    /// Get user resume item with media type.
    /// - Parameters:
    ///   - mediaType: media type.
    ///   - params: additional parameters.
    ///   - completion: completion callback.
    public func getResumeItems(mediaType: MediaType, params: [String: Any], completion: @escaping EmbyListCompletion) {
        let url = baseURL.appendingPathComponent("Users/\(userId)/Items/Resume")
        request(.get, url: url, params: params, completion: completion)
    }
    
    /// Get user resume item with media type.
    /// - Parameters:
    ///   - mediaType: media type.
    ///   - params: additional parameters.
    /// - Returns: return resume items.
    public func getResumeItems(mediaType: MediaType, params: [String: Any]) async throws -> ListItemResponse {
        try await withCheckedThrowingContinuation({ continuation in
            getResumeItems(mediaType: mediaType, params: params) { result in
                continuation.resume(with: result)
            }
        })
    }
    
    /// Get user latest items.
    /// - Parameters:
    ///   - params: additional parameters.
    ///   - completion: completion callback.
    public func getLatestItems(params: [String: Any], completion: @escaping EmbyItemsCompletion) {
        let url = baseURL.appendingPathComponent("Users/\(userId)/Items/Latest")
        request(.get, url: url, params: params, completion: completion)
    }
    
    /// Get user latest items.
    /// - Parameter params: additional parameters.
    /// - Returns: return user latest items.
    public func getLatestItems(params: [String: Any]) async throws -> [EmbyItem] {
        try await withCheckedThrowingContinuation({ continuation in
            getLatestItems(params: params) { result in
                continuation.resume(with: result)
            }
        })
    }
    
    /// Get Emby item detail response.
    /// - Parameters:
    ///   - item: Instance of Emby Item.
    ///   - completion: Completion callback.
    public func getItemDetail(item: EmbyItem, completion: @escaping (Result<EmbyItem, Error>) -> Void) {
        let url = baseURL.appendingPathComponent("Users/\(userId)/Items/\(item.id)")
        request(.get, url: url, completion: completion)
    }
    
    /// Get Emby item detail response.
    /// - Parameters:
    ///   - item: The id of Emby Item.
    ///   - completion: Completion callback.
    public func getItemDetail(itemId: String, completion: @escaping (Result<EmbyItem, Error>) -> Void) {
        let url = baseURL.appendingPathComponent("Users/\(userId)/Items/\(itemId)")
        request(.get, url: url, completion: completion)
    }
    
    public func getItemDetail(itemId: String) async throws -> EmbyItem {
        try await withCheckedThrowingContinuation { continuation in
            getItemDetail(itemId: itemId) { result in
                continuation.resume(with: result)
            }
        }
    }
    
    public func getAlbumItems(parentId: String, completion: @escaping EmbyListCompletion) {
        let url = baseURL.appendingPathComponent("Users/\(userId)/Items")
        var params: [String: Any] = [:]
        params["ParentId"] = parentId
        request(.get, url: url, params: params, completion: completion)
    }
    
    public func getAlbumItems(parentId: String) async throws -> ListItemResponse {
        try await withCheckedThrowingContinuation { continuation in
            getAlbumItems(parentId: parentId) { result in
                continuation.resume(with: result)
            }
        }
    }
    
    @discardableResult
    public func getItems(params: [String: Any], completion: @escaping EmbyListCompletion) -> HTTPResult {
        let url = baseURL.appendingPathComponent("Users/\(userId)/Items")
        return request(.get, url: url, params: params, completion: completion)
    }
    
    public func getItems(params: [String: Any]) async throws -> ListItemResponse {
        try await withCheckedThrowingContinuation({ continuation in
            getItems(params: params) { result in
                continuation.resume(with: result)
            }
        })
    }
    
    public func updateFavoriteStatus(itemId: String, isFavorite: Bool, completion: @escaping (Result<UpdateFavoriteStatusResponse, Error>) -> Void) {
        let url = baseURL.appendingPathComponent("Users/\(userId)/FavoriteItems/\(itemId)")
        let method: HTTPMethod = isFavorite ? .post: .delete
        request(method, url: url, completion: completion)
    }
    
    public func updateFavoriteStatus(itemId: String, isFavorite: Bool) async throws -> UpdateFavoriteStatusResponse {
        try await withCheckedThrowingContinuation { continuation in
            updateFavoriteStatus(itemId: itemId, isFavorite: isFavorite) { result in
                continuation.resume(with: result)
            }
        }
    }
    
    /// Mark item as played.
    /// - Parameters:
    ///   - itemId: ItemId.
    ///   - asPlayed: played.
    ///   - completion: Completion callback.
    public func markPlayed(itemId: String, asPlayed: Bool = true, completion: @escaping (Result<MarkPlayedResponse, Error>) -> Void) {
        let url = baseURL.appendingPathComponent("Users/\(userId)/PlayedItems/\(itemId)")
        let method: HTTPMethod = asPlayed ? .post: .delete
        request(method, url: url, completion: completion)
    }
    
    /// Mark item as played.
    /// - Parameters:
    ///   - itemId: ItemId.
    ///   - asPlayed: played.
    /// - Returns: mark played result.
    public func markPlayed(itemId: String, asPlayed: Bool = true) async throws -> MarkPlayedResponse {
        try await withCheckedThrowingContinuation({ continuation in
            markPlayed(itemId: itemId, asPlayed: asPlayed) { result in
                continuation.resume(with: result)
            }
        })
    }
    
    public func deleteItem(itemId: String, completion: @escaping (Result<Void, Error>) -> Void) {
        let url = baseURL.appendingPathComponent("Items/\(itemId)/Delete")
        var httpheaders = [String: String]()
        httpheaders[HTTPAuthorizationHeaderKey] = authorizationHeader
        if let token = accessToken {
            httpheaders["X-Emby-Token"] = token
        }
        if !userAgent.isEmpty {
            httpheaders["User-Agent"] = userAgent
        }
        Just.request(.post, url: url, headers: httpheaders, asyncCompletionHandler: { response in
            DispatchQueue.main.async {
                self.handleVoidResponse(response, completion: completion)
            }
        })
    }
    
    public func deleteItem(itemId: String) async throws {
        try await withCheckedThrowingContinuation { continuation in
            deleteItem(itemId: itemId) { result in
                continuation.resume(with: result)
            }
        }
    }
    
    public func delete(itemId: String, completion: @escaping (Result<Void, Error>) -> Void) {
        let url = baseURL.appendingPathComponent("Items/\(itemId)")
        var httpheaders = [String: String]()
        httpheaders[HTTPAuthorizationHeaderKey] = authorizationHeader
        if let token = accessToken {
            httpheaders["X-Emby-Token"] = token
        }
        if !userAgent.isEmpty {
            httpheaders["User-Agent"] = userAgent
        }
        Just.request(.delete, url: url, headers: httpheaders, asyncCompletionHandler: { response in
            DispatchQueue.main.async {
                self.handleVoidResponse(response, completion: completion)
            }
        })
    }
    
    public func getAlbums(parentId: String, startIndex: Int, completion: @escaping (Result<ListItemResponse, Error>) -> Void) {
        let url = baseURL.appendingPathComponent("Users/\(userId)/Items")
        var params: [String: Any] = [:]
        params["IncludeItemTypes"] = "MusicAlbum"
        params["Recursive"] = true
        params["StartIndex"] = startIndex
        params["ParentId"] = parentId
        params["EnableImageTypes"] = "Primary"
        request(.get, url: url, params: params, completion: completion)
    }
    
    public func getAlbums(parentId: String, startIndex: Int) async throws -> ListItemResponse {
        try await withCheckedThrowingContinuation { continuation in
            getAlbums(parentId: parentId, startIndex: startIndex) { result in
                continuation.resume(with: result)
            }
        }
    }
    
    public func hideFromResume(itemId: String, completion: @escaping (Result<MarkPlayedResponse, Error>) -> Void) {
        let url = baseURL.appendingPathComponent("Users/\(userId)/Items/\(itemId)/HideFromResume")
        let params = ["Hide": true]
        request(.post, url: url, params: params, completion: completion)
    }
    
    public func hideFromResume(itemId: String) async throws -> MarkPlayedResponse {
        try await withCheckedThrowingContinuation { continuation in
            hideFromResume(itemId: itemId) { result in
                continuation.resume(with: result)
            }
        }
    }
    
    public func getStreamInfo(itemId: String, startTimeTicks: Int64, isPlayback: Bool, autoOpenLiveStream: Bool,  streamMetadata: EmbyStreamMetadata, completion: @escaping (Result<MediaSourcesResponse, Error>) -> Void) {
        let url = baseURL.appendingPathComponent("Items/\(itemId)/PlaybackInfo")
        var params: [String: Any] = [:]
        params["UserId"] = userId
        params["StartTimeTicks"] = startTimeTicks
        params["IsPlayback"] = isPlayback
        params["AutoOpenLiveStream"] = autoOpenLiveStream
        params["MaxStreamingBitrate"] = 42000000
        if let sourceId = streamMetadata.sourceInfo?.id {
            params["MediaSourceId"] = sourceId
        }
        if let audioStreamIndex = streamMetadata.audioStream?.index {
            params["AudioStreamIndex"] = audioStreamIndex
        }
        if let subtitleStreamIndex = streamMetadata.subtitleStream?.index {
            params["SubtitleStreamIndex"] = subtitleStreamIndex
        }
        let builder = DeviceProfileBuilder()
        let profile = DeviceProfileWrapper(deviceProfile: builder.build())
        let jsonString = profile.json
        let headers = ["Content-Type": "application/json"]
        request(.post, url: url, params: params, headers: headers, requestBody: jsonString.data(using: .utf8), completion: completion)
    }
    
    public func getStreamInfo(itemId: String, startTimeTicks: Int64, isPlayback: Bool, autoOpenLiveStream: Bool,  streamMetadata: EmbyStreamMetadata) async throws -> MediaSourcesResponse {
        try await withCheckedThrowingContinuation { continuation in
            getStreamInfo(itemId: itemId, startTimeTicks: startTimeTicks, isPlayback: isPlayback, autoOpenLiveStream: autoOpenLiveStream, streamMetadata: streamMetadata) { result in
                continuation.resume(with: result)
            }
        }
    }
}

// MARK: - Items
extension EmbyClient {
    
    public func getItemsCounts(completion: @escaping (Result<EmbyItemsCounts, Error>) -> Void) {
        let url = baseURL.appendingPathComponent("Items/Counts")
        request(.get, url: url, completion: completion)
    }
    
    public func refreshLibrary(libraryId: String, params: [String: Any], completion: @escaping (Result<Void, Error>) -> Void) {
        let url = baseURL.appendingPathComponent("Items/\(libraryId)/Refresh")
        var httpheaders = [String: String]()
        httpheaders[HTTPAuthorizationHeaderKey] = authorizationHeader
        if let token = accessToken {
            httpheaders["X-Emby-Token"] = token
        }
        if !userAgent.isEmpty {
            httpheaders["User-Agent"] = userAgent
        }
        Just.request(.post, url: url, params: params, headers: httpheaders, asyncCompletionHandler: { response in
            DispatchQueue.main.async {
                self.handleVoidResponse(response, completion: completion)
            }
        })
    }
    
    public func refreshLibrary(libraryId: String, params: [String: Any]) async throws {
        try await withCheckedThrowingContinuation { continuation in
            refreshLibrary(libraryId: libraryId, params: params) { result in
                continuation.resume(with: result)
            }
        }
    }
    
    /// Get similar items of some emby item.
    /// - Parameters:
    ///   - itemId: itemId.
    ///   - params: additional parameters.
    ///   - completion: completion callback.
    public func getSimilarItems(itemId: String, params: [String: Any], completion: @escaping EmbyListCompletion) {
        let url = baseURL.appendingPathComponent("Items/\(itemId)/Similar")
        request(.get, url: url, params: params, completion: completion)
    }
    
    /// Get similar items of some emby item.
    /// - Parameters:
    ///   - itemId: itemId.
    ///   - params: additional parameters.
    /// - Returns: return `ListItemResponse` object.
    public func getSimilarItems(itemId: String, params: [String: Any]) async throws -> ListItemResponse {
        try await withCheckedThrowingContinuation({ continuation in
            getSimilarItems(itemId: itemId, params: params) { result in
                continuation.resume(with: result)
            }
        })
    }
    
    public func getItemSpecialFeatures(itemId: String, completion: @escaping EmbyItemsCompletion) {
        let url = baseURL.appendingPathComponent("Users/\(userId)/Items/\(itemId)/SpecialFeatures")
        request(.get, url: url, completion: completion)
    }
    
    public func getItemSpecialFeatures(itemId: String) async throws -> [EmbyItem] {
        try await withCheckedThrowingContinuation { continuation in
            getItemSpecialFeatures(itemId: itemId) { result in
                continuation.resume(with: result)
            }
        }
    }
    
    /// Gets local trailers for an item.
    /// - Parameters:
    ///   - itemId: Item Id.
    ///   - completion: Completion callback.
    public func getLocalTrailers(itemId: String, completion: @escaping EmbyItemsCompletion) {
        let url = baseURL.appendingPathComponent("Users/\(userId)/Items/\(itemId)/LocalTrailers")
        request(.get, url: url, completion: completion)
    }
    
    /// Gets local trailers for an item.
    /// - Parameter itemId: Item Id.
    /// - Returns: Local trailer items.
    public func getLocalTrailers(itemId: String) async throws -> [EmbyItem] {
        try await withCheckedThrowingContinuation { continuation in
            getLocalTrailers(itemId: itemId) { result in
                continuation.resume(with: result)
            }
        }
    }
    
    public func getRecommendations(params: [String: Any], completion: @escaping (Result<RecommendationsResponse, Error>) -> Void) {
        let url = baseURL.appendingPathComponent("Movies/Recommendations")
        request(.get, url: url, params: params, completion: completion)
    }
    
    public func getRecommendations(params: [String: Any]) async throws -> RecommendationsResponse {
        try await withCheckedThrowingContinuation { continuation in
            getRecommendations(params: params) { result in
                continuation.resume(with: result)
            }
        }
    }
    
    public func thumbnailURL(of item: EmbyItem, maxWidth: Int, maxHeight: Int) -> URL? {
        let url = baseURL.appendingPathComponent("Items/\(item.id)/Images")
        let urlString: String
        
        if let imageTags = item.imageTags, !imageTags.isEmpty, let tag = imageTags.first {
            if let thumb = imageTags["Thumb"] {
                urlString = url.absoluteString.appending("/Thumb?maxWidth=800&tag=\(thumb)&quality=90")
            } else if let primary = imageTags["Primary"] {
                urlString = url.absoluteString.appending("/Primary?maxWidth=800&tag=\(primary)&quality=90")
            } else {
                urlString = url.absoluteString.appending("/\(tag.key)?maxWidth=800&tag=\(tag.value)&quality=90")
            }
        } else if let tag = item.backdropImageTags?.first, !tag.isEmpty {
            urlString = url.absoluteString.appending("/Backdrop?maxWidth=800&tag=\(tag)&quality=90")
        } else if let tag = item.parentBackdropImageTags?.first, !tag.isEmpty, let parentBackdropId = item.parentBackdropItemId {
            urlString = baseURL.appendingPathComponent("Items/\(parentBackdropId)/Images").absoluteString.appending("/Backdrop?maxWidth=800&tag=\(tag)&quality=90")
        } else {
            urlString = baseURL.absoluteString.appending("/Items/\(item.id)/Images/Primary?maxHeight=\(maxHeight)&maxWidth=\(maxWidth)&quality=90")
        }
        return URL(string: urlString)
    }
    
    public func backdropURL(of item: EmbyItem, maxWidth: Int = 800) -> URL? {
        if let tag = item.backdropImageTags?.first, !tag.isEmpty {
            let url = baseURL.appendingPathComponent("Items/\(item.id)/Images")
            let urlString = url.absoluteString.appending("/Backdrop?maxWidth=\(maxWidth)&tag=\(tag)&quality=90")
            return URL(string: urlString)
        } else if let tag = item.parentBackdropImageTags?.first, let parentBackdropItemId = item.parentBackdropItemId {
            let url = baseURL.appendingPathComponent("Items/\(parentBackdropItemId)/Images")
            let urlString = url.absoluteString.appending("/Backdrop/0?maxWidth=\(maxWidth)&tag=\(tag)&quality=90")
            return URL(string: urlString)
        }
        return nil
    }
    
    public func getImageUrlString(id: String, type: EmbyImageType, width: Int, tag: String) -> String {
        let url = baseURL.appendingPathComponent("Items/\(id)/Images")
        return url.absoluteString.appending("/\(type.rawValue)?maxWidth=\(width)&tag=\(tag)&quality=90")
    }
    
    public func getItemTypes(params: [String: Any]) async throws -> ItemTypeResponse {
        try await withCheckedThrowingContinuation { continuation in
            getItemTypes(params: params) { result in
                continuation.resume(with: result)
            }
        }
    }
    
    @discardableResult
    public func getItemTypes(params: [String: Any], completion: @escaping (Result<ItemTypeResponse, Error>) -> Void) -> HTTPResult {
        let url = baseURL.appendingPathComponent("ItemTypes")
        return request(.get, url: url, params: params, completion: completion)
    }
    
    public func getPlaybackInfo(item: EmbyItem, startTimeTicks: Int64, isPlayback: Bool, autoOpenLiveStream: Bool, completion: @escaping (Result<MediaSourcesResponse, Error>) -> Void) {
        let url = baseURL.appendingPathComponent("Items/\(item.id)/PlaybackInfo")
        var params: [String: Any] = [:]
        params["UserId"] = userId
        params["StartTimeTicks"] = startTimeTicks
        params["IsPlayback"] = isPlayback
        params["AutoOpenLiveStream"] = autoOpenLiveStream
        params["MaxStreamingBitrate"] = 40000000
        
        let builder = DeviceProfileBuilder()
        let profile = DeviceProfileWrapper(deviceProfile: builder.build())
        let jsonString = profile.json
        let headers = ["Content-Type": "application/json"]
        request(.post, url: url, params: params, headers: headers, requestBody: jsonString.data(using: .utf8), completion: completion)
    }
    
    public func getPlaybackInfo(item: EmbyItem, startTimeTicks: Int64, isPlayback: Bool, autoOpenLiveStream: Bool) async throws -> MediaSourcesResponse {
        try await withCheckedThrowingContinuation { continuation in
            getPlaybackInfo(item: item, startTimeTicks: startTimeTicks, isPlayback: isPlayback, autoOpenLiveStream: autoOpenLiveStream) { result in
                continuation.resume(with: result)
            }
        }
    }
}

// MARK: - Audio
extension EmbyClient {
    
    public func getAudioStreamUrl(itemId: String) -> URL? {
        let url = baseURL.appendingPathComponent("Audio/\(itemId)/universal")
        let builder = DeviceProfileBuilder().build()
        var params: [String: Any] = [:]
        params["UserId"] = userId
        params["DeviceId"] = EmbyClient.deviceId
        params["MaxStreamingBitrate"] = 40000000
        params["Container"] = builder.directPlayProfiles?.first?.audioCodec ?? "mp3"
        params["TranscodingContainer"] = builder.transcodingProfiles?.first?.audioCodec ?? "aac"
        params["TranscodingProtocol"] = builder.transcodingProfiles?.first?._protocol ?? "hls"
        params["AudioCodec"] = "aac"
        params["PlaySessionId"] = String(format: "%.0f", Date().timeIntervalSince1970 * 1000)
        params["api_key"] = accessToken ?? ""
        params["EnableRedirection"] = true
        
        var components: [(String, String)] = []
        for (key, value) in params.sorted(by: { $0.key < $1.key }) {
            components += self.queryComponents(key, value)
        }
        let query = (components.map { "\($0)=\($1)" }).joined(separator: "&")
        return URL(string: url.absoluteString.appending("?\(query)"))
    }
    
}

// MARK: - Video
extension EmbyClient {
    
    public func getAdditionalVideoParts(itemId: String, params: [String: Any], completion: @escaping EmbyListCompletion) {
        let url = baseURL.appendingPathComponent("Videos/\(itemId)/AdditionalParts")
        var parameters = params
        parameters["UserId"] = userId
        request(.get, url: url, params: params, completion: completion)
    }
    
    public func getAdditionalVideoParts(itemId: String, params: [String: Any]) async throws -> ListItemResponse {
        try await withCheckedThrowingContinuation { continuation in
            getAdditionalVideoParts(itemId: itemId, params: params) { result in
                continuation.resume(with: result)
            }
        }
    }
}

// MARK: - Genres
extension EmbyClient {
    
    public func getGenreItems(params: [String: Any], completion: @escaping EmbyListCompletion) {
        let url = baseURL.appendingPathComponent("Genres")
        request(.get, url: url, params: params, completion: completion)
    }
    
    public func getGenreItems(params: [String: Any]) async throws -> ListItemResponse {
        try await withCheckedThrowingContinuation { continuation in
            getGenreItems(params: params) { result in
                continuation.resume(with: result)
            }
        }
    }
}

// MARK: - Shows
extension EmbyClient {
    
    /// Get episodes of show.
    /// - Parameters:
    ///   - showId: showId
    ///   - params: additional parameters.
    ///   - completion: completion callback.
    public func getEpisodes(showId: String, params: [String: Any], completion: @escaping EmbyListCompletion) {
        let url = baseURL.appendingPathComponent("Shows/\(showId)/Episodes")
        request(.get, url: url, params: params, completion: completion)
    }
    
    public func getEpisodes(showId: String, params: [String: Any]) async throws -> ListItemResponse {
        try await withCheckedThrowingContinuation { continuation in
            getEpisodes(showId: showId, params: params) { result in
                continuation.resume(with: result)
            }
        }
    }
    
    public func getSeasons(itemId: String, params: [String: Any], completion: @escaping EmbyListCompletion) {
        let url = baseURL.appendingPathComponent("Shows/\(itemId)/Seasons")
        request(.get, url: url, params: params, completion: completion)
    }
    
    public func getSeasons(itemId: String, params: [String: Any]) async throws -> ListItemResponse {
        try await withCheckedThrowingContinuation { continuation in
            getSeasons(itemId: itemId, params: params) { result in
                continuation.resume(with: result)
            }
        }
    }
    
    /// Get upcoming espisodes.
    /// - Parameters:
    ///   - params: additional parameters.
    ///   - completion: completion callback.
    public func getUpcomingEpisodes(params: [String: Any], completion: @escaping EmbyListCompletion) {
        let url = baseURL.appendingPathComponent("Shows/Upcoming")
        request(.get, url: url, params: params, completion: completion)
    }
    
    public func getUpcomingEpisodes(params: [String: Any]) async throws -> ListItemResponse {
        try await withCheckedThrowingContinuation { continuation in
            getUpcomingEpisodes(params: params) { result in
                continuation.resume(with: result)
            }
        }
    }
    
    /// Get next up shows.
    /// - Parameters:
    ///   - params: parameters.
    ///   - completion: completion block.
    public func getNextUpEpisodes(params: [String: Any], completion: @escaping EmbyListCompletion) {
        let url = baseURL.appendingPathComponent("Shows/NextUp")
        request(.get, url: url, params: params, completion: completion)
    }
    
    public func getNextUpEpisodes(params: [String: Any]) async throws -> ListItemResponse {
        try await withCheckedThrowingContinuation { continuation in
            getNextUpEpisodes(params: params) { result in
                continuation.resume(with: result)
            }
        }
    }
}

// MARK: - Persons
extension EmbyClient {
    
    public func getPersons(params: [String: Any], completion: @escaping EmbyListCompletion) {
        let url = baseURL.appendingPathComponent("Persons")
        request(.get, url: url, params: params, completion: completion)
    }
    
    public func getPersons(params: [String: Any]) async throws -> ListItemResponse {
        try await withCheckedThrowingContinuation { continuation in
            getPersons(params: params) { result in
                continuation.resume(with: result)
            }
        }
    }
    
    public func getArtists(params: [String: Any], completion: @escaping EmbyListCompletion) {
        let url = baseURL.appendingPathComponent("Artists")
        request(.get, url: url, params: params, completion: completion)
    }
    
    public func getArtists(params: [String: Any]) async throws -> ListItemResponse {
        try await withCheckedThrowingContinuation { continuation in
            getArtists(params: params) { result in
                continuation.resume(with: result)
            }
        }
    }
}

// MARK: - Studios
extension EmbyClient {
    
    public func getStudioItems(params: [String: Any], completion: @escaping EmbyListCompletion) {
        let url = baseURL.appendingPathComponent("Studios")
        request(.get, url: url, params: params, completion: completion)
    }
    
    public func getStudioItems(params: [String: Any]) async throws -> ListItemResponse {
        try await withCheckedThrowingContinuation { continuation in
            getStudioItems(params: params) { result in
                continuation.resume(with: result)
            }
        }
    }
}

// MARK: - Sessions
extension EmbyClient {
    
    public func reportSessionStart(info: PlaybackStartInfo, completion: @escaping ((Result<Void, Error>) -> Void)) {
        let url = baseURL.appendingPathComponent("Sessions/Playing")
        report(url: url, body: info.json.data(using: .utf8), completion: completion)
    }
    
    public func reportSessionStart(info: PlaybackStartInfo) async throws {
        try await withCheckedThrowingContinuation { continuation in
            reportSessionStart(info: info) { result in
                continuation.resume(with: result)
            }
        }
    }
    
    public func reportSessionProgress(info: PlaybackProgressInfo, completion: @escaping ((Result<Void, Error>) -> Void)) {
        let url = baseURL.appendingPathComponent("Sessions/Playing/Progress")
        report(url: url, body: info.json.data(using: .utf8), completion: completion)
    }
    
    public func reportSessionProgress(info: PlaybackProgressInfo) async throws {
        try await withCheckedThrowingContinuation { continuation in
            reportSessionProgress(info: info) { result in
                continuation.resume(with: result)
            }
        }
    }
    
    public func reportSessionStopped(info: PlaybackStopInfo, completion: @escaping ((Result<Void, Error>) -> Void)) {
        let url = baseURL.appendingPathComponent("Sessions/Playing/Stopped")
        report(url: url, body: info.json.data(using: .utf8), completion: completion)
    }
    
    public func reportSessionStopped(info: PlaybackStopInfo) async throws {
        try await withCheckedThrowingContinuation { continuation in
            reportSessionStopped(info: info) { result in
                continuation.resume(with: result)
            }
        }
    }
    
    private func report(url: URL, body: Data?, completion: @escaping ((Result<Void, Error>) -> Void)) {
        var headers = [String: String]()
        headers[HTTPAuthorizationHeaderKey] = authorizationHeader
        if let token = accessToken {
            headers["X-Emby-Token"] = token
        }
        headers["Content-Type"] = "application/json"
        headers["User-Agent"] = userAgent
        Just.post(url, headers: headers, requestBody: body, asyncCompletionHandler: { result in
            DispatchQueue.main.async {
                if let error = result.error {
                    completion(.failure(error))
                } else {
                    completion(.success(()))
                }
            }
        })
    }
}

// MARK: - HTTP Request
extension EmbyClient {
        
    @discardableResult
    public func request<T: Codable>(_ method: HTTPMethod,
                                    url: URLComponentsConvertible,
                                    params: [String: Any] = [:],
                                    data: [String: Any] = [:],
                                    json: Any? = nil,
                                    headers: [String: String] = [:],
                                    files: [String: HTTPFile] = [:],
                                    requestBody: Data? = nil,
                                    progressHandler: ((HTTPProgress) -> Void)? = nil,
                                    completion: @escaping (Result<T, Error>) -> Void) -> HTTPResult {
        
        var httpheaders = headers
        httpheaders[HTTPAuthorizationHeaderKey] = authorizationHeader
        if let token = accessToken {
            httpheaders["X-Emby-Token"] = token
        }
        httpheaders["User-Agent"] = userAgent
        
        let result = Just.request(method, url: url, params: params, data: data, json: json,
                     headers: httpheaders, files: files, requestBody: requestBody, asyncProgressHandler: { progress in
            DispatchQueue.main.async {
                progressHandler?(progress)
            }
        }, asyncCompletionHandler: { response in
            DispatchQueue.main.async {
                self.handleResponse(response,
                                    method: method,
                                    url: url,
                                    params: params,
                                    data: data,
                                    json: json,
                                    headers: headers,
                                    requestBody: requestBody,
                                    progressHandler: progressHandler,
                                    completion: completion)
            }
        })
        return result
    }
    
    private func handleVoidResponse(
        _ response: HTTPResult,
        treatNonEmptyBodyAsError: Bool = false,
        completion: @escaping (Result<Void, Error>) -> Void
    ) {
        if let error = response.error {
            if response.statusCode == 401 {
                accessTokenInvalidHandler?()
            }
            completion(.failure(error))
            return
        }
        if !response.ok {
            let code = response.statusCode ?? -1
            if code == 401 {
                accessTokenInvalidHandler?()
            }
            let bodyText = response.text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let lowered = bodyText.lowercased()
            let isHTML = lowered.hasPrefix("<!doctype html") || lowered.hasPrefix("<html")
            let statusText = code > 0 ? HTTPURLResponse.localizedString(forStatusCode: code) : "unknown error"
            let message = (!bodyText.isEmpty && !isHTML) ? bodyText : "HTTP \(code) \(statusText)"
            completion(.failure(NSError(
                domain: EmbyClient.client,
                code: code,
                userInfo: [
                    NSLocalizedDescriptionKey: message,
                    NSLocalizedFailureReasonErrorKey: message
                ]
            )))
            return
        }
        if treatNonEmptyBodyAsError, let text = response.text, !text.isEmpty {
            completion(.failure(NSError(
                domain: EmbyClient.client,
                code: -1,
                userInfo: [
                    NSLocalizedDescriptionKey: text,
                    NSLocalizedFailureReasonErrorKey: text
                ]
            )))
            return
        }
        completion(.success(()))
    }
    
    func handleResponse<T: Codable>(_ response: HTTPResult,
                        method: HTTPMethod,
                        url: URLComponentsConvertible,
                        params: [String: Any] = [:],
                        data: [String: Any] = [:],
                        json: Any? = nil,
                        headers: [String: String] = [:],
                        requestBody: Data? = nil,
                        progressHandler: ((HTTPProgress) -> Void)? = nil,
                        completion: @escaping (Result<T, Error>) -> Void) {
        if let err = response.error {
            if response.statusCode == 401 {
                accessTokenInvalidHandler?()
            }
            completion(.failure(err))
        } else {
            if response.json == nil, response.text != nil {
                if response.statusCode == 401 {
                    accessTokenInvalidHandler?()
                }
                completion(.failure(EmbyError.serverError(response)))
            } else {
                if let content = response.content {
                    do {
                        let result = try JSONDecoder().decode(T.self, from: content)
                        completion(.success(result))
                    } catch {
                        print(error)
                        completion(.failure(error))
                    }
                } else {
                    completion(.failure(EmbyError.jsonDecodeError(response)))
                }
            }
        }
    }
    
    func queryComponents(_ key: String, _ value: Any) -> [(String, String)] {
        var components: [(String, String)] = []
        if let dictionary = value as? [String: Any] {
            for (nestedKey, value) in dictionary {
                components += queryComponents("\(key)[\(nestedKey)]", value)
            }
        } else if let array = value as? [Any] {
            for value in array {
                components += queryComponents("\(key)", value)
            }
        } else {
            components.append((
                percentEncodeString(key),
                percentEncodeString("\(value)"))
            )
        }
        return components
    }
    
    func percentEncodeString(_ originalObject: Any) -> String {
        if originalObject is NSNull {
            return "null"
        } else {
            var reserved = CharacterSet.urlQueryAllowed
            reserved.remove(charactersIn: ": #[]@!$&'()*+, ;=")
            return String(describing: originalObject)
                .addingPercentEncoding(withAllowedCharacters: reserved) ?? ""
        }
    }
}

public func secondsFromEmbyTicks(_ ticks: Int64) -> Int64 {
    return ticks / 10_000_000
}

/// Type representing an empty value. Use `Empty.value` to get the static instance.
public struct Empty: Codable {
    /// Static `Empty` instance used for all `Empty` responses.
    public static let value = Empty()
}
