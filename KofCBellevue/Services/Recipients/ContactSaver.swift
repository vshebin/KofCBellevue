//
//  ContactSaver.swift
//  KofCBellevue
//
//  Created by Shebin Vins on 12/9/26.
//

import Foundation
import Contacts

struct ContactSaver {
    enum SaveResult {
        case saved
        case alreadyExists
    }

    func save(name: String, phone: String?, email: String?) async throws -> SaveResult {
        let store = CNContactStore()
        let granted = try await store.requestAccess(for: .contacts)
        guard granted else {
            throw NSError(
                domain: "KoCContacts",
                code: 2,
                userInfo: [NSLocalizedDescriptionKey:
                    "Contacts access was not granted. You can allow it in iPhone Settings."]
            )
        }

        if let phone, !phone.isEmpty, try contactExists(phone: phone, store: store) {
            return .alreadyExists
        }

        let contact = CNMutableContact()
        let parts = name.split(separator: " ", maxSplits: 1).map(String.init)
        contact.givenName = parts.first ?? name
        contact.familyName = parts.count > 1 ? parts[1] : ""
        contact.organizationName = "Knights of Columbus Bellevue"

        if let phone, !phone.isEmpty {
            contact.phoneNumbers = [
                CNLabeledValue(label: CNLabelPhoneNumberMobile,
                               value: CNPhoneNumber(stringValue: phone))
            ]
        }
        if let email, !email.isEmpty {
            contact.emailAddresses = [
                CNLabeledValue(label: CNLabelWork, value: email as NSString)
            ]
        }

        let request = CNSaveRequest()
        request.add(contact, toContainerWithIdentifier: nil)
        try store.execute(request)
        return .saved
    }

    private func contactExists(phone: String, store: CNContactStore) throws -> Bool {
        let digits = phone.filter(\.isNumber)
        guard !digits.isEmpty else { return false }
        let keys = [CNContactPhoneNumbersKey as CNKeyDescriptor]
        let request = CNContactFetchRequest(keysToFetch: keys)
        var found = false
        try store.enumerateContacts(with: request) { contact, stop in
            for number in contact.phoneNumbers {
                let existing = number.value.stringValue.filter(\.isNumber)
                if existing.hasSuffix(digits) || digits.hasSuffix(existing), !existing.isEmpty {
                    found = true
                    stop.pointee = true
                    return
                }
            }
        }
        return found
    }
}
