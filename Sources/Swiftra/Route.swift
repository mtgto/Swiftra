// SPDX-FileCopyrightText: 2020 mtgto <hogerappa@gmail.com>
// SPDX-License-Identifier: Apache-2.0

public struct Route: Sendable {
    public let matcher: Matcher
    public let handler: HandlerType
}
