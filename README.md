# SmartQuote AI - Project Features & Functionality
<img width="1331" height="1165" alt="image" src="https://github.com/user-attachments/assets/d9c99840-a8dd-4744-8b08-2843161d2020" />


---

## 👥 Role-Based Dashboards & Workflows

SmartQuote AI employs a strict Role-Based Access Control (RBAC) mechanism. The application experience changes dynamically depending on the authenticated user's role:

### 1. Admin Dashboard
*   **User Onboarding:** Approves or rejects registration requests submitted via the Sign-Up screen.
*   **User Directory Management:** Views all registered system users, their active roles, and allows editing or deleting accounts.
*   **Global Overrides:** Full visibility into system data, including clients, products, and generated quotations.

### 2. Manager Dashboard
*   **Performance Analytics:** Interactive visual metrics showing revenue trends, quotation statuses (Draft, Approved, Sent), and client distributions.
*   **Discount Approvals:** A dedicated screen to approve or reject discount requests. If a salesperson requests a discount exceeding their assigned threshold (default 15%), it is routed to the manager for validation.
*   **Internal Messaging:** Allows managers to send announcements, instructions, or direct messages to employees.
*   **Campaign Management:** Reviews scheduled outreach campaigns, tracks success metrics, and overrides schedules.

### 3. Employee (Salesperson) Dashboard
*   **Data Management:** Full CRUD operations on Clients and Products.
*   **Quotation Builder:** Creates customized quotations by selecting products, modifying quantities, applying tax structures, and adding custom client metadata.
*   **Outreach Delivery:** Shares generated quotes directly with the client using pre-configured WhatsApp, SMS, or Email templates.
*   **Manager Communication:** Receives broadcasted manager updates and requests approval for special pricing terms.

### 4. Bot Manager Dashboard
*   **AI Performance Monitoring:** A dashboard dedicated to assessing the accuracy and precision of the underlying LLM modules.
*   **Deterministic Evaluation:** Reviews reports evaluating:
    *   **Tone Personalization:** Whether generated emails/messages match historical communication styles.
    *   **Data Sanitization:** Verifies if key client attributes are successfully incorporated or removed without leakage.

### 5. Dev Team Dashboard
*   **System Diagnostics:** Inspects app logs, checks database connectivity states, and monitors CPU/Memory/API request latencies.
*   **Configuration Manager:** Dynamically view and configure global settings such as LLM endpoints, WhatsApp gateway numbers, and API keys.

<img width="2513" height="1003" alt="image" src="https://github.com/user-attachments/assets/8f8cb603-7c98-4135-818f-604f725313b2" />

---

## 🛠️ Core Functional Modules

### 📝 Smart Quotation Engine
*   **Line-Item Pricing Calculator:** Combines base prices, GST percentages, additional taxes, and handling charges automatically.
*   **Custom Fields Expansion:** Allows users to define custom attributes (e.g., PAN, Industry Type, Years in Business for clients; Warranty Period or Category for products) without database schema modifications.
*   **PDF Compiler:** Automatically compiles quotations into highly professional, print-ready PDF files using `pdf` package widgets. Supports direct printing via wireless thermal/laser printers or native file sharing.

### 🧠 Gemini AI Integration
*   **Tone Matching Engine:** Analyzes the salesperson's past communications to generate follow-up letters or quotation emails that perfectly match the desired style (e.g., Formal, Casual, Sales-driven, or Technical).
*   **Data Sanitization:** Ensures that sensitive internal client information is sanitized according to corporate policies before sharing external emails.

### 📢 Omnichannel Campaign Dispatcher
*   **Scheduling System:** Enables scheduling campaigns to run at a specific future date and time. An active background cron runner (`Timer.periodic`) triggers campaign actions automatically.
*   **SMTP Email Delivery:** Dispatches personalized emails containing quotation PDF attachments using secure Google App Passwords and SMTP.
*   **Twilio SMS & WhatsApp Gateway:** Programmatic messaging via Twilio integrations, falling back to local `url_launcher` intents.

### 💾 Dual Persistence Architecture
*   **Production Database (Native):** Connects to a standard MySQL server using TCP connections. Auto-generates database schemas and seeds default system tables on startup.
*   **Mock State Mode (Web):** Since standard web browsers do not support direct TCP sockets to MySQL, the system automatically redirects state storage to a mock-database layer stored inside the browser's `SharedPreferences`, ensuring zero-config local testing.
