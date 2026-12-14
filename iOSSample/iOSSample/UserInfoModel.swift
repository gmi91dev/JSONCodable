//
//  PersonModel.swift
//  JSONCodable
//
//  Created by gmi91 on 2024/5/26.
//

import Foundation
import JSONCodable

@JCCodable
struct Student: Codable {
    var info: Person = Person()
    var scores: [Score] = [Score]()
    var parents: [Person]?

    @JCFormat(.iso8601)
    var updatedAt: Date = Date(timeIntervalSince1970: 0)

    @JCIgnored
    var cache: [String: Any] = [:]
}

@JCCodable
struct Score: Codable {
    var title: String = ""
    var point: Double = 0.0
}

@JCCodable
struct Person: Codable {
    
    enum Gender: String, Codable {
        case male, female, unknown
    }
    
    struct WorkState: RawRepresentable, Codable {
        
        static let working = WorkState(rawValue: "1")
        static let nowork = WorkState(rawValue: "-1")
        static let underway = WorkState(rawValue: "0")
        static let unknown = WorkState(rawValue: "")
        
        let rawValue: String
        
    }
    
    var name: String = ""
    var age: Int = 0
    var gender: Gender = .unknown
    var isLocal: Bool = false
    var title: String = ""
    @JCAlias("work_state")
    var workState: WorkState = .unknown
    
    var workStateDesc: String {
        switch workState.rawValue {
            case WorkState.nowork.rawValue:
                return "无业"
            case WorkState.underway.rawValue:
                return "找工作中"
            case WorkState.working.rawValue:
                return "固定工作"
            default:
                return "未知"
        }
    }
    
    var genderDesc: String {
        switch gender {
            case .male:
                return "男"
            case .female:
                return "女"
            case .unknown:
                return "未知"
        }
    }
    
}
