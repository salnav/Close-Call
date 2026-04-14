//
//  UDPConnection.swift
//  Close Call
//
//  Created by Salman Navroz on 1/24/26.
//

import Network

typealias UDPConnection = NetworkConnection<Coder<RTPPacket, RTPPacket, RTPCoder>>
