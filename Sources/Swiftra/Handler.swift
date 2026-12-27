// SPDX-FileCopyrightText: 2020 mtgto <hogerappa@gmail.com>
// SPDX-License-Identifier: Apache-2.0

import NIO

public typealias Handler = @Sendable (Request) throws -> Response
public typealias FutureHandler = @Sendable (Request) -> EventLoopFuture<Response>
public typealias AsyncHandler = @Sendable (Request) async throws -> Response
public typealias ErrorHandler = @Sendable (Request, Error) -> Response

public enum HandlerType: Sendable {
    case normal(Handler)
    case future(FutureHandler)
    case error(ErrorHandler)
}
