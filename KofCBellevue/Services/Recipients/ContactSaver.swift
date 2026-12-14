//
//  ContactSaver.swift
//  KofCBellevue
//
//  Created by Shebin Vins on 12/9/26.
//

//
//  ContactSaver.swift
//  KofCBellevue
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

        let cleanPhone = phone?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let cleanEmail = email?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""

        if try contactExists(phone: cleanPhone, email: cleanEmail, store: store) {
            return .alreadyExists
        }

        let contact = CNMutableContact()
        let parts = name.split(separator: " ", maxSplits: 1).map(String.init)
        contact.givenName = parts.first ?? name
        contact.familyName = parts.count > 1 ? parts[1] : ""
        contact.organizationName = "Knights of Columbus Bellevue"

        if !cleanPhone.isEmpty {
            contact.phoneNumbers = [
                CNLabeledValue(label: CNLabelPhoneNumberMobile,
                               value: CNPhoneNumber(stringValue: cleanPhone))
            ]
        }
        if !cleanEmail.isEmpty {
            contact.emailAddresses = [
                CNLabeledValue(label: CNLabelWork, value: cleanEmail as NSString)
            ]
        }

        let request = CNSaveRequest()
        request.add(contact, toContainerWithIdentifier: nil)
        try store.execute(request)
        return .saved
    }

    private func phoneKey(_ raw: String) -> String {
        let digits = raw.filter(\.isNumber)
        return digits.count >= 10 ? String(digits.suffix(10)) : digits
    }

    private func contactExists(phone: String, email: String, store: CNContactStore) throws -> Bool {
        let wantedPhone = phoneKey(phone)
        let wantedEmail = email.lowercased()
        guard !wantedPhone.isEmpty || !wantedEmail.isEmpty else { return false }

        let keys: [CNKeyDescriptor] = [
            CNContactPhoneNumbersKey as CNKeyDescriptor,
            CNContactEmailAddressesKey as CNKeyDescriptor
        ]
        let request = CNContactFetchRequest(keysToFetch: keys)
        var found = false

        try store.enumerateContacts(with: request) { contact, stop in
            let phoneMatch = !wantedPhone.isEmpty && contact.phoneNumbers.contains {
                phoneKey($0.value.stringValue) == wantedPhone
            }
            let emailMatch = !wantedEmail.isEmpty && contact.emailAddresses.contains {
                String($0.value).lowercased() == wantedEmail
            }
            if phoneMatch || emailMatch {
                found = true
                stop.pointee = true
            }
        }
        return found
    }
}

