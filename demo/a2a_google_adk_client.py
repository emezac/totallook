#!/usr/bin/env python3
"""
Agent-to-Agent (A2A) Protocol Client — Inspired by Google ADK (Agent Development Kit)
Tests TotalLook Engine's remote multi-tenant agent endpoints via HTTP A2A Protocol.
"""

import os
import sys
import json
import urllib.request
import urllib.error
from dataclasses import dataclass
from typing import Dict, Any, List, Optional

# ANSI Color codes for styled terminal feedback
CYAN = "\033[96m"
GREEN = "\033[92m"
YELLOW = "\033[93m"
RED = "\033[91m"
BOLD = "\033[1m"
RESET = "\033[0m"

DEFAULT_BASE_URL = os.getenv("TOTALLOOK_URL", "http://localhost:5001")
DEFAULT_A2A_KEY  = os.getenv("A2A_KEY", "key_aurora_demo_123")

@dataclass
class AgentCard:
    id: str
    name: str
    input_fields: List[str]

@dataclass
class TotalLookResult:
    status: str
    garment: Dict[str, Any]
    vto_image_url: Optional[str]
    rationale: str

class A2AGoogleADKClient:
    """
    Google ADK style A2A Protocol Client for consuming multi-tenant agent services.
    """

    def __init__(self, base_url: str = DEFAULT_BASE_URL, a2a_key: str = DEFAULT_A2A_KEY):
        self.base_url = base_url.rstrip('/')
        self.a2a_key = a2a_key

    def _post(self, endpoint: str, payload: Optional[Dict[str, Any]] = None) -> Dict[str, Any]:
        url = f"{self.base_url}{endpoint}"
        headers = {
            "Content-Type": "application/json",
            "X-A2A-Key": self.a2a_key,
            "User-Agent": "Google-ADK-Python-A2AClient/1.0"
        }

        data = json.dumps(payload).encode('utf-8') if payload else None
        req = urllib.request.Request(url, data=data, headers=headers, method="POST")

        try:
            with urllib.request.urlopen(req) as response:
                body = response.read().decode('utf-8')
                return json.loads(body)
        except urllib.error.HTTPError as e:
            error_body = e.read().decode('utf-8')
            print(f"{RED}❌ A2A Protocol HTTP Error ({e.code}): {error_body}{RESET}")
            sys.exit(1)
        except urllib.error.URLError as e:
            print(f"{RED}❌ Connection Error: Cannot connect to {url}. Is the server running? ({e.reason}){RESET}")
            sys.exit(1)

    def fetch_agent_cards(self) -> List[AgentCard]:
        """
        Discovers remote agent capabilities via POST /api/v1/a2a/agent_cards
        """
        print(f"{CYAN}📡 Discovering Agent Cards from {self.base_url}/api/v1/a2a/agent_cards...{RESET}")
        res = self._post("/api/v1/a2a/agent_cards")

        protocol = res.get("protocol")
        account_name = res.get("account", {}).get("name", "Unknown Account")
        print(f"{GREEN}✓ Protocol: {protocol} v{res.get('version')} | Account: {account_name}{RESET}")

        cards = []
        for raw in res.get("agents", []):
            card = AgentCard(
                id=raw.get("id"),
                name=raw.get("name"),
                input_fields=raw.get("input", [])
            )
            cards.append(card)
            print(f"  • {BOLD}[{card.id}]{RESET} {card.name} (Inputs: {', '.join(card.input_fields)})")

        return cards

    def invoke_total_look(self, consumer_ref: str, selfie_url: str, body_photo_url: str,
                          collection: str = "mens_tuxedos") -> TotalLookResult:
        """
        Invokes TotalLookCoordinatorAgent via POST /api/v1/a2a/invoke
        """
        print(f"\n{CYAN}🚀 Invoking TotalLookCoordinatorAgent via A2A Protocol...{RESET}")
        payload = {
            "consumer_ref": consumer_ref,
            "selfie_url": selfie_url,
            "body_photo_url": body_photo_url,
            "collection": collection,
        }

        res = self._post("/api/v1/a2a/invoke", payload)

        return TotalLookResult(
            status=res.get("status", "unknown"),
            garment=res.get("garment", {}),
            vto_image_url=res.get("vto_image_url"),
            rationale=res.get("rationale", "")
        )

def main():
    print(f"{BOLD}{CYAN}======================================================={RESET}")
    print(f"{BOLD}{CYAN} 👗 INDEPENDENT A2A PROTOCOL PYTHON CLIENT{RESET}")
    print(f"{BOLD}{CYAN} TotalLook Engine Remote Agent Invocation{RESET}")
    print(f"{BOLD}{CYAN}======================================================={RESET}\n")

    client = A2AGoogleADKClient()

    # Step 1: Discover Agent Capabilities
    cards = client.fetch_agent_cards()

    # Step 2: Invoke Agentic Pipeline
    result = client.invoke_total_look(
        consumer_ref="client_mateo_101",
        selfie_url=f"{DEFAULT_BASE_URL}/demo-assets/aurora-demo-face.jpg",
        body_photo_url=f"{DEFAULT_BASE_URL}/demo-assets/aurora-demo-body.png"
    )

    # Step 3: Present Structured Result
    print(f"\n{BOLD}{GREEN}✨ A2A INVOCATION SUCCESSFUL ✨{RESET}")
    print(f"-------------------------------------------------------")
    print(f"{BOLD}📌 Status:{RESET}        {YELLOW}{result.status}{RESET}")
    print(f"{BOLD}👗 Garment Name:{RESET}  {result.garment.get('name')} (SKU: {result.garment.get('sku')})")
    print(f"{BOLD}🎨 Primary Color:{RESET} {result.garment.get('primary_color_hex')}")
    print(f"{BOLD}🖼️ VTO Image URL:{RESET} {result.vto_image_url}")
    print(f"{BOLD}💡 Rationale:{RESET}     {result.rationale}")
    print(f"-------------------------------------------------------\n")

if __name__ == "__main__":
    main()
