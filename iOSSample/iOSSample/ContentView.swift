//
//  ContentView.swift
//  iOSSample
//
//  Created by gmi91 on 2025/5/9.
//

import SwiftUI
import Foundation
import JSONCodable

struct ContentView: View {
    
    @StateObject
    private var vm = ViewModel()
        
    var body: some View {
        VStack(spacing: 6) {
            
            Button {
                vm.getStudentInfo()
            } label: {
                Text("刷新")
            }
            .padding(.bottom, 20)
            
            Text("姓名：" + vm.student.info.name)
            Text("年龄：\(vm.student.info.age)")
            Text("性别：" + vm.student.info.genderDesc)
            HStack(spacing: 4) {
                Image(systemName: vm.student.info.isLocal ? "checkmark.circle.fill" : "circle")
                    .foregroundColor(vm.student.info.isLocal ? .blue : .gray)
                Text("本地人")
            }
            Text("更新时间：" + vm.student.updatedAt.formatted(date: .abbreviated, time: .shortened))
            
            Rectangle()
                .frame(height: 20)
                .foregroundColor(.clear)
            
            Text("Scores:")
                .font(.system(.title2))
            
            LazyVStack {
                ForEach(vm.student.scores, id: \.title) { item in
                    HStack(spacing: 0) {
                        Text(item.title)
                        Text(": " + String(format: "%.1f", item.point))
                    }
                }
            }
            
            Text("Parents:")
                .font(.system(.title2))
            
            if let tmp = vm.student.parents {
                LazyVStack {
                    ForEach(tmp, id: \.title) { item in
                        HStack(spacing: 0) {
                            Text(item.title)
                            Text(": " + item.name)
                            Text(", " + String(item.age))
                            Text(", " + item.workStateDesc)
                        }
                    }
                }
            }
            
            if !vm.report.isEmpty {
                Divider()
                Text(vm.report)
                    .font(.system(size: 12, design: .monospaced))
                    .foregroundColor(.secondary)
            }

        }
        .font(.system(size: 16))
        .padding()
    }
    
    
    
}

#Preview {
    ContentView()
}

@MainActor
final class ViewModel: ObservableObject {
    
    @Published
    var student: Student
    
    @Published
    var report: String = ""
    
    init() {
        self.student = Student()
        JCDiagnostics.isEnabled = true
    }
    
    init(_ student: Student) {
        self.student = student
    }
    
    func getStudentInfo() {
        
        JCDiagnostics.reporter = { [weak self] report in
            let text = report.summary
            Task { @MainActor in
                self?.report = text
            }
        }
        
        var tmp = Student()
        let mData = #"{"info": {"name": "李小四","gender": "male", "age": "8", "isLocal": 1}, "scores": [{"title": "语文", "point": 30.8}, {"title": "数学", "point": "90"}], "parents": [{"title": "爸爸", "name": "李四", "age": 35, "isLocal": true, "work_state": "1"}, {"title": "妈妈", "name": "王桂花", "age": 32, "isLocal": false, "work_state": "-1"}], "updatedAt": "2024-05-26T08:00:00Z"}"#
        do {
            let m = try JSONDecoder().decode(Student.self, from: Data(mData.utf8))
            tmp = m
        } catch {
            report = "解析失败：\(error.localizedDescription)"
        }
        student = tmp
    }
    
}
