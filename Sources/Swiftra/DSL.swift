// SPDX-FileCopyrightText: 2020 mtgto <hogerappa@gmail.com>
// SPDX-License-Identifier: Apache-2.0

import Foundation
import NIO
import NIOHTTP1

@resultBuilder public struct DSLMaker {
    public static func buildBlock(_ routes: Route...) -> [Route] {
        return routes
    }
}

public func get(_ path: String, handler: @escaping Handler) -> Route {
    return createRoute(method: .GET, path: path, handler: .normal(handler))
}

public func get(_ path: String, handler: @escaping AsyncHandler) -> Route {
    return createRoute(method: .GET, path: path, handler: .future(futureHandler(from: handler)))
}

@available(*, deprecated, message: "Use get with an async handler instead")
public func futureGet(_ path: String, handler: @escaping FutureHandler) -> Route {
    return createRoute(method: .GET, path: path, handler: .future(handler))
}

public func post(_ path: String, handler: @escaping Handler) -> Route {
    return createRoute(method: .POST, path: path, handler: .normal(handler))
}

public func post(_ path: String, handler: @escaping AsyncHandler) -> Route {
    return createRoute(method: .POST, path: path, handler: .future(futureHandler(from: handler)))
}

@available(*, deprecated, message: "Use post with an async handler instead")
public func futurePost(_ path: String, handler: @escaping FutureHandler) -> Route {
    return createRoute(method: .POST, path: path, handler: .future(handler))
}

public func handle(_ method: HTTPMethod, _ path: String, handler: @escaping Handler) -> Route {
    return createRoute(method: method, path: path, handler: .normal(handler))
}

public func handle(_ method: HTTPMethod, _ path: String, handler: @escaping AsyncHandler) -> Route {
    return createRoute(method: method, path: path, handler: .future(futureHandler(from: handler)))
}

@available(*, deprecated, message: "Use handle with an async handler instead")
public func futureHandle(_ method: HTTPMethod, _ path: String, handler: @escaping FutureHandler) -> Route {
    return createRoute(method: method, path: path, handler: .future(handler))
}

// Handler for no route matching
public func notFound(handler: @escaping Handler) -> Route {
    let matcher = AllMatcher()
    return Route(matcher: matcher, handler: .normal(handler))
}

public func notFound(handler: @escaping AsyncHandler) -> Route {
    let matcher = AllMatcher()
    return Route(matcher: matcher, handler: .future(futureHandler(from: handler)))
}

// Handler for error handling
public func error(handler: @escaping ErrorHandler) -> Route {
    let matcher = AllMatcher()
    return Route(matcher: matcher, handler: .error(handler))
}

private func createRoute(method: HTTPMethod, path: String, handler: HandlerType) -> Route {
    let matcher = PathMatcher(method: method, path: path)
    return Route(matcher: matcher, handler: handler)
}

private func futureHandler(from handler: @escaping AsyncHandler) -> FutureHandler {
    return { request in
        let promise = request.makePromise(of: Response.self)
        promise.completeWithTask { try await handler(request) }
        return promise.futureResult
    }
}
