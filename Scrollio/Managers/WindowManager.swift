//
//  WindowManager.swift
//  Mos
//  管理窗口创建及初始化
//  Created by Caldis on 2018/2/24.
//  Copyright © 2018年 Caldis. All rights reserved.
//

import Cocoa

class WindowManager {
    
    // 单例
    static let shared = WindowManager()
    init() {}
    
    // 引用列表
    var refs = [String: NSWindowController]()
    
}

/**
 * 窗口控制
 **/
extension WindowManager {
    // 显示对应 Identifier 的窗口
    func showWindow(withIdentifier identifier: String, withTitle title: String? = nil) {
        // 检查是否在引用列表中
        guard let windowController = refs[identifier] else {
            // 如果不存在, 则从 Storyboard 获取一个实例并保存到引用列表中
            let windowController = Utils.instantiateControllerFromStoryboard(withIdentifier: identifier) as NSWindowController
            if let windowTitle = title {
                windowController.window?.title = windowTitle
            }
            refs[identifier] = windowController
            // 重试
            showWindow(withIdentifier: identifier, withTitle: title)
            return
        }
        // 显示
        windowController.showWindow(self)
        // 前置并激活（已打开窗口也要置顶）
        if let window = windowController.window {
            if window.isMiniaturized {
                window.deminiaturize(self)
            }
            window.makeKeyAndOrderFront(self)
            window.orderFrontRegardless()
        }
        NSApp.activate(ignoringOtherApps: true)
        // 显示 Dock 图标
        Utils.showDockIcon()
    }
    // 关闭对应 Identifier 的窗口
    func hideWindow(withIdentifier identifier: String, destroy: Bool = false) {
        // 隐藏 Dock 图标
        Utils.hideDockIcon()
        // 销毁实例
        if destroy, let windowController = refs.removeValue(forKey: identifier) {
            // A frame name belongs to one living window: while this one had it, the next
            // window could not take it and forgot where the user put it. The closed window
            // lives on for a moment, on macOS 26 until another one takes its place.
            _ = windowController.window?.setFrameAutosaveName("")
            letGoOfContent(of: windowController)
        }
    }

    /// How long after its closing a window gives up its content: it has gone from the
    /// screen by then (the content is never seen to go).
    static let contentDelay: TimeInterval = 1

    /// Takes the content out of a window that closes, so that it goes even if the window
    /// itself stays: macOS 26 keeps the window that had the keyboard last (`NSApplication`
    /// holds it until another one takes its place), which for a menu bar app is for hours,
    /// and with Settings every pane that was shown, its previews, menus and pictures stayed
    /// as well. The next window is made anew in any case.
    private func letGoOfContent(of windowController: NSWindowController) {
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.contentDelay) {
            guard let window = windowController.window else { return }
            // The toolbar follows the content's split view.
            window.toolbar = nil
            window.contentViewController = nil
            window.contentView = nil
        }
    }
}
