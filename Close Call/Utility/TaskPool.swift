//
//  TaskPool.swift
//  Close Call
//
//  Created by Salman Navroz on 12/25/25.
//

class TaskPool<Success: Sendable, Failure: Error> {
    private var tasks: [Task<Success, Failure>] = []

    func add(_ task: Task<Success, Failure>) {
        tasks.append(task)
    }

    func cancelAll() {
        tasks.forEach { $0.cancel() }
        tasks.removeAll()
    }
}
