// SPDX-FileCopyrightText: 2020 mtgto <hogerappa@gmail.com>
// SPDX-License-Identifier: Apache-2.0

import NIO
import NIOConcurrencyHelpers
import NIOHTTP1

public final class App: Sendable {
    private struct State: Sendable {
        var defaultHeaders: [(String, String)] = []
        var loopGroup: EventLoopGroup! = nil
        var routes: [Route] = []
        var defaultHandler: HandlerType? = nil
        var errorHandler: ErrorHandler? = nil
    }

    private let state = NIOLockedValueBox(State())

    public var defaultHeaders: [(String, String)] {
        get { self.state.withLockedValue { $0.defaultHeaders } }
        set { self.state.withLockedValue { $0.defaultHeaders = newValue } }
    }

    public init(@DSLMaker routing: () -> [Route] = { () in [] }) {
        self.addRoutes(routes: routing())
    }

    public func addRoutes(@DSLMaker routing: () -> [Route]) {
        self.addRoutes(routes: routing())
    }

    private func addRoutes(routes: [Route]) {
        self.state.withLockedValue { state in
            for route in routes {
                switch route.handler {
                case .error(let handler):
                    state.errorHandler = handler
                case .normal, .future:
                    if route.matcher is AllMatcher {
                        state.defaultHandler = route.handler
                    } else {
                        state.routes.append(route)
                    }
                }
            }
        }
    }

    public func start(_ port: Int, host: String = "0.0.0.0") throws {
        let loopGroup = MultiThreadedEventLoopGroup(numberOfThreads: System.coreCount)
        self.state.withLockedValue { $0.loopGroup = loopGroup }
        let reuseAddrOpt = ChannelOptions.socket(SocketOptionLevel(SOL_SOCKET), SO_REUSEADDR)
        let bootstrap = ServerBootstrap(group: loopGroup)
            .serverChannelOption(ChannelOptions.backlog, value: 256)
            .serverChannelOption(reuseAddrOpt, value: 1)
            .childChannelInitializer { (channel) -> EventLoopFuture<Void> in
                channel.eventLoop.makeCompletedFuture {
                    try channel.pipeline.syncOperations.configureHTTPServerPipeline()
                    try channel.pipeline.syncOperations.addHandler(HTTPHandler(self))
                }
            }
            .childChannelOption(ChannelOptions.socket(IPPROTO_TCP, TCP_NODELAY), value: 1)
            .childChannelOption(reuseAddrOpt, value: 1)
            .childChannelOption(ChannelOptions.maxMessagesPerRead, value: 1)

        let serverChannel = try bootstrap.bind(host: host, port: port).wait()
        #if DEBUG
            log.info("Server running on:", serverChannel.localAddress!)
        #endif
        //try serverChannel.closeFuture.wait()
    }

    public func stop(_ callback: @escaping @Sendable (Error?) -> Void) {
        let loopGroup = self.state.withLockedValue { $0.loopGroup! }
        loopGroup.shutdownGracefully { (error) in
            self.state.withLockedValue { $0.loopGroup = nil }
            callback(error)
        }
    }

    final class HTTPHandler: ChannelInboundHandler {
        typealias InboundIn = HTTPServerRequestPart

        private let app: App
        private var request: Request! = nil
        private var buffer: ByteBuffer! = nil

        init(_ app: App) {
            self.app = app
        }

        func handlerAdded(context: ChannelHandlerContext) {
            self.buffer = context.channel.allocator.buffer(capacity: 0)
        }

        private func handleResponse(channel: Channel, response: Response) {
            let responseData = response.data()
            let headers = self.app.defaultHeaders + response.createHeaders() + [("Content-Length", "\(responseData.count)")]
            let head = HTTPResponseHead(version: .http1_1, status: response.status(), headers: HTTPHeaders(headers))
            _ = channel.write(HTTPServerResponsePart.head(head))
            let buffer = channel.allocator.buffer(bytes: responseData)
            _ = channel.write(HTTPServerResponsePart.body(.byteBuffer(buffer)))
            _ = channel.writeAndFlush(HTTPServerResponsePart.end(nil)).map {
                channel.close()
            }
        }

        private func handleError(_ error: Error, channel: Channel) {
            if let handler = self.app.state.withLockedValue({ $0.errorHandler }) {
                let response = handler(self.request, error)
                self.handleResponse(channel: channel, response: response)
            } else {
                self.handleResponse(
                    channel: channel,
                    response: .text("Internal Server Error", status: .internalServerError, contentType: ContentType.textPlain.withCharset()))
            }
        }

        func channelRead(context: ChannelHandlerContext, data: NIOAny) {
            let reqPart = unwrapInboundIn(data)

            switch reqPart {
            case .head(let header):
                self.buffer.clear()
                self.request = Request(header: header, remoteAddress: context.remoteAddress, eventLoop: context.eventLoop)
            case .body(buffer: var body):
                self.buffer.writeBuffer(&body)
            case .end:
                let channel = context.channel
                self.request.body = self.buffer
                let state = self.app.state.withLockedValue { $0 }
                do {
                    let route = state.routes.first(where: { route in
                        if case .success(let match) = route.matcher.match(request: self.request) {
                            self.request.match = .success(match)
                            return true
                        } else {
                            return false
                        }
                    })
                    let handlerType = route?.handler ?? state.defaultHandler
                    if case .normal(let handler) = handlerType {
                        let response = try handler(self.request)
                        self.handleResponse(channel: channel, response: response)
                    } else if case .future(let handler) = handlerType {
                        let loopBoundSelf = NIOLoopBound(self, eventLoop: context.eventLoop)
                        handler(self.request).hop(to: context.eventLoop).whenComplete { (result) in
                            if case .success(let response) = result {
                                loopBoundSelf.value.handleResponse(channel: channel, response: response)
                            } else if case .failure(let error) = result {
                                loopBoundSelf.value.handleError(error, channel: channel)
                            }
                        }
                    } else {
                        self.handleResponse(channel: channel, response: .text("Not Found", status: .notFound))
                    }
                } catch {
                    self.handleError(error, channel: channel)
                }
            }
        }
    }
}
