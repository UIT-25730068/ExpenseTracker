import JWT
import Vapor

struct UserPayload: JWTPayload, Authenticatable {
    var subject: SubjectClaim
    var expiration: ExpirationClaim

    init(userID: UUID, lifetime: TimeInterval = 7 * 24 * 3600) {
        self.subject = SubjectClaim(value: userID.uuidString)
        self.expiration = ExpirationClaim(value: Date().addingTimeInterval(lifetime))
    }

    var userID: UUID? { UUID(uuidString: subject.value) }

    func verify(using signer: JWTSigner) throws {
        try expiration.verifyNotExpired()
    }
}

/// Reads `Authorization: Bearer <jwt>`. An invalid/expired token simply leaves the request
/// unauthenticated; `UserPayload.guardMiddleware()` then answers 401.
struct JWTUserAuthenticator: AsyncBearerAuthenticator {
    func authenticate(bearer: BearerAuthorization, for request: Request) async throws {
        guard let payload = try? request.jwt.verify(bearer.token, as: UserPayload.self) else { return }
        request.auth.login(payload)
    }
}

extension Request {
    func requireUserID() throws -> UUID {
        guard let id = try auth.require(UserPayload.self).userID else {
            throw Abort(.unauthorized)
        }
        return id
    }
}
