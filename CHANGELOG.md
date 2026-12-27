CHANGELOG
====
## v0.7.0 (2026-12-27)

### Added

- Support Swift Concurrency. `get`, `post`, `handle` and `notFound` accept `async` handlers
- `Request`, `Response` and `Match` conform to `Sendable`

### Changed

- `App` is now a `final` class and can no longer be subclassed
- `App`, `Route`, `HandlerType` and `Matcher` conform to `Sendable`, and handlers and the callback of `App.stop` are `@Sendable`
- Fix data races when `App` is modified while it is running, or when a future handler returns a future of another event loop
- Respond with `404 Not Found` when no route matches and `notFound` is not registered. Previously the request was left without a response
- Require Swift 5.6 and macOS 10.15 or later
- Require SwiftNIO 2.49.0 or later, and update SwiftNIO to 2.106.1

### Deprecated

- `futureGet`, `futurePost` and `futureHandle`. Use `get`, `post` and `handle` with an `async` handler instead

### Removed

- Drop CocoaPods support. Use Swift Package Manager instead

## v0.6.0 (2025-02-13)

### Changed

- Update SwiftNIO to 2.40.0

### Added

- Add new argument `jsonEncoder` to `Response.init?(json:status:contentType:headers:jsonEncoder:)`

## v0.5.0 (2021-04-30)

### Changed

- Support Swift 5.4 (`@resultHandler`)
- Refactor App source code
- Update SwiftNIO to 2.28.0

## v0.4.0 (2021-02-20)

### Added

- Add new method `Request.data()` to get request body

### Changed

- Update SwiftNIO to 2.26.0
- Add Ubuntu to test environment

## v0.3.1 (2021-01-01)

### Changed

- Call error handler for future handler
- Add missing argument of headers to create json response

## v0.3.0 (2020-12-28)

### Added

- Add accessor to set response headers
- Support default response headers

### Changed

- Set `charset=utf-8` to `Content-Type` header by default

## v0.2.1 (2020-12-26)

### Changed

- Fix status code of response code is always 200 OK

## v0.2.0 (2020-12-26)

### Added

- Support query params
- Add error handler
- Add default handler to handle no route is matched
- Add tests of Request

## v0.1.1 (2020-12-20)

### Changed

- Fix to create EventLoopGroup each app start

## v0.1.0 (2020-12-20)

- First release
