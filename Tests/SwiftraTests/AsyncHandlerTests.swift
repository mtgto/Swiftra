// SPDX-FileCopyrightText: 2026 mtgto <hogerappa@gmail.com>
// SPDX-License-Identifier: Apache-2.0

import Foundation
import NIO
import NIOHTTP1
import XCTest

@testable import Swiftra

private func suspend() async throws {
    try await Task.sleep(nanoseconds: 1_000_000)
}

class AsyncHandlerTests: XCTestCase {
    struct TestError: Error {}

    /// Sends a raw HTTP request to `app` over a connected socket pair, and returns the raw response.
    private func send(_ request: String, to app: App) throws -> String {
        #if os(Linux)
            let streamType = Int32(SOCK_STREAM.rawValue)
        #else
            let streamType = SOCK_STREAM
        #endif
        var sockets: [Int32] = [-1, -1]
        XCTAssertEqual(socketpair(AF_UNIX, streamType, 0, &sockets), 0)
        let client = FileHandle(fileDescriptor: sockets[0], closeOnDealloc: true)

        let group = MultiThreadedEventLoopGroup(numberOfThreads: 1)
        defer { try? group.syncShutdownGracefully() }
        let channel = try ClientBootstrap(group: group)
            .channelInitializer { channel in
                channel.eventLoop.makeCompletedFuture {
                    try channel.pipeline.syncOperations.configureHTTPServerPipeline()
                    try channel.pipeline.syncOperations.addHandler(App.HTTPHandler(app))
                }
            }
            .withConnectedSocket(sockets[1])
            .wait()

        let timeout = channel.eventLoop.scheduleTask(in: .seconds(5)) {
            XCTFail("No response")
            channel.close(promise: nil)
        }
        client.write(request.data(using: .utf8)!)
        let response = client.readDataToEndOfFile()
        timeout.cancel()
        return String(data: response, encoding: .utf8)!
    }

    private func assert(_ response: String, status: String, body: String, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(response.hasPrefix("HTTP/1.1 \(status)\r\n"), response, file: file, line: line)
        XCTAssertTrue(response.hasSuffix("\r\n\r\n\(body)"), response, file: file, line: line)
    }

    func testAsyncHandlers() throws {
        let app = App {
            get("/hello/:name") { req in
                try await suspend()
                return .text("Hello \(req.params("name", default: "guest"))")
            }
            post("/echo") { req in
                try await suspend()
                return .data(req.data() ?? Data())
            }
            handle(.PUT, "/put") { req in
                try await suspend()
                return .text("put", status: .created)
            }
        }
        assert(try send("GET /hello/swift HTTP/1.1\r\n\r\n", to: app), status: "200 OK", body: "Hello swift")
        assert(try send("POST /echo HTTP/1.1\r\nContent-Length: 4\r\n\r\nping", to: app), status: "200 OK", body: "ping")
        assert(try send("PUT /put HTTP/1.1\r\nContent-Length: 0\r\n\r\n", to: app), status: "201 Created", body: "put")
    }

    func testAsyncHandlerError() throws {
        let app = App {
            get("/error") { req in
                try await suspend()
                throw TestError()
            }
        }
        assert(
            try send("GET /error HTTP/1.1\r\n\r\n", to: app), status: "500 Internal Server Error", body: "Internal Server Error")
        app.addRoutes {
            error { req, error in
                .text("\(req.path) \(error is TestError)", status: .badGateway)
            }
        }
        assert(try send("GET /error HTTP/1.1\r\n\r\n", to: app), status: "502 Bad Gateway", body: "/error true")
    }

    func testFutureOfAnotherEventLoop() throws {
        let group = MultiThreadedEventLoopGroup(numberOfThreads: 1)
        defer { try? group.syncShutdownGracefully() }
        let app = App {
            Route(
                matcher: PathMatcher(method: .GET, path: "/future"),
                handler: .future { _ in group.next().submit { .text("future") } })
            Route(
                matcher: PathMatcher(method: .GET, path: "/error"),
                handler: .future { _ in group.next().submit { throw TestError() } })
            error { req, error in
                .text("\(req.path) \(error is TestError)", status: .badGateway)
            }
        }
        assert(try send("GET /future HTTP/1.1\r\n\r\n", to: app), status: "200 OK", body: "future")
        assert(try send("GET /error HTTP/1.1\r\n\r\n", to: app), status: "502 Bad Gateway", body: "/error true")
    }

    func testAsyncNotFound() throws {
        let app = App {
            notFound { req in
                try await suspend()
                return .text("async not found", status: .notFound)
            }
            get("/sync") { req in
                .text("sync")
            }
        }
        assert(try send("GET /unknown HTTP/1.1\r\n\r\n", to: app), status: "404 Not Found", body: "async not found")
        assert(try send("GET /sync HTTP/1.1\r\n\r\n", to: app), status: "200 OK", body: "sync")
    }

    func testSyncNotFound() throws {
        let app = App {
            notFound { req in
                .text("sync not found", status: .notFound)
            }
            get("/sync") { req in
                .text("sync")
            }
        }
        assert(try send("GET /unknown HTTP/1.1\r\n\r\n", to: app), status: "404 Not Found", body: "sync not found")
    }

    func testDefaultNotFound() throws {
        let app = App {
            get("/sync") { req in
                .text("sync")
            }
        }
        assert(try send("GET /unknown HTTP/1.1\r\n\r\n", to: app), status: "404 Not Found", body: "Not Found")
        assert(try send("POST /sync HTTP/1.1\r\nContent-Length: 0\r\n\r\n", to: app), status: "404 Not Found", body: "Not Found")
        assert(try send("GET /sync HTTP/1.1\r\n\r\n", to: app), status: "200 OK", body: "sync")
    }

    static var allTests: [(String, (AsyncHandlerTests) -> () throws -> Void)] {
        [
            ("testAsyncHandlers", testAsyncHandlers),
            ("testAsyncHandlerError", testAsyncHandlerError),
            ("testFutureOfAnotherEventLoop", testFutureOfAnotherEventLoop),
            ("testAsyncNotFound", testAsyncNotFound),
            ("testSyncNotFound", testSyncNotFound),
            ("testDefaultNotFound", testDefaultNotFound),
        ]
    }
}
