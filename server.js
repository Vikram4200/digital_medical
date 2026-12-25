const express = require('express');
const cors = require('cors');
const helmet = require('helmet');
const rateLimit = require('express-rate-limit');
const { Pool } = require('pg');
const bcrypt = require('bcrypt');
const jwt = require('jsonwebtoken');
require('dotenv').config();

const app = express();
app.use(helmet());
app.use(cors());
app.use(express.json({ limit: '1mb' }));

// Rate Limiting (Spam / DDoS protection)
const apiLimiter = rateLimit({
    windowMs: 15 * 60 * 1000, // 15 minutes
    max: 300,
    message: { error: 'Too many requests, please try again later.' }
});
app.use('/api/', apiLimiter);

const JWT_SECRET = process.env.JWT_SECRET || 'change_this_in_render_env';

// Database Connection Pool (Tuned for high concurrency)
const pool = new Pool({
    connectionString: process.env.DATABASE_URL,
    ssl: { rejectUnauthorized: false },
    max: 20,
    idleTimeoutMillis: 30000,
    connectionTimeoutMillis: 5000
});

// Helper: 'MM/YYYY' -> 'YYYY-MM-DD' (last day of month)
function parseExpiryToDate(expiryStr) {
    if (!expiryStr || !expiryStr.includes('/')) return null;
    const parts = expiryStr.trim().split('/');
    if (parts.length !== 2) return null;
    const month = parseInt(parts[0], 10);
    const year = parseInt(parts[1], 10);
    if (isNaN(month) || isNaN(year) || month < 1 || month > 12 || year < 2000) return null;
    const lastDay = new Date(year, month, 0).getDate();
    return `${year}-${String(month).padStart(2, '0')}-${String(lastDay).padStart(2, '0')}`;
}

// Auto-Initialize DB Schema, Columns & Indexes on Render Startup
const initializeDB = async () => {
    try {
        await pool.query(`ALTER TABLE sales_invoices ADD COLUMN IF NOT EXISTS customer_name VARCHAR(255);`);
        await pool.query(`
            CREATE TABLE IF NOT EXISTS sale_items (
                item_id SERIAL PRIMARY KEY,
                invoice_id INTEGER REFERENCES sales_invoices(invoice_id) ON DELETE CASCADE,
                medicine_name VARCHAR(255) NOT NULL,
                quantity NUMERIC(10, 2) NOT NULL,
                mrp NUMERIC(10, 2) NOT NULL
            );
        `);

        await pool.query(`ALTER TABLE shop_inventory ALTER COLUMN quantity TYPE NUMERIC(10,2);`);
        await pool.query(`ALTER TABLE shop_inventory ADD COLUMN IF NOT EXISTS tablets_per_strip INTEGER DEFAULT 1;`);
        await pool.query(`ALTER TABLE sale_items ALTER COLUMN quantity TYPE NUMERIC(10,2);`);
        await pool.query(`UPDATE shop_inventory SET tablets_per_strip = 1 WHERE tablets_per_strip IS NULL;`);

        // Scalable Search & Expiry Date Upgrades
        await pool.query(`CREATE EXTENSION IF NOT EXISTS pg_trgm;`);
        await pool.query(`ALTER TABLE shop_inventory ADD COLUMN IF NOT EXISTS expiry_date_dt DATE;`);
        await pool.query(`
            UPDATE shop_inventory
            SET expiry_date_dt = (
                date_trunc('month', to_date('01/' || expiry_date, 'DD/MM/YYYY')) + interval '1 month - 1 day'
            )::date
            WHERE expiry_date ~ '^(0[1-9]|1[0-2])/[0-9]{4}$'
              AND expiry_date_dt IS NULL;
        `);

        // Composite & Trigram Indexes (1 Lakh+ shops ready)
        await pool.query(`CREATE INDEX IF NOT EXISTS idx_inv_owner_name ON shop_inventory (owner_id, medicine_name);`);
        await pool.query(`CREATE INDEX IF NOT EXISTS idx_inv_owner_barcode ON shop_inventory (owner_id, barcode);`);
        await pool.query(`CREATE INDEX IF NOT EXISTS idx_inv_owner_qty ON shop_inventory (owner_id, quantity);`);
        await pool.query(`CREATE INDEX IF NOT EXISTS idx_inv_owner_expiry ON shop_inventory (owner_id, expiry_date_dt);`);
        await pool.query(`CREATE INDEX IF NOT EXISTS idx_sales_owner_date ON sales_invoices (owner_id, sale_date DESC);`);
        await pool.query(`CREATE INDEX IF NOT EXISTS idx_sales_owner_mobile ON sales_invoices (owner_id, customer_mobile);`);
        await pool.query(`CREATE INDEX IF NOT EXISTS idx_sale_items_invoice ON sale_items (invoice_id);`);
        await pool.query(`CREATE INDEX IF NOT EXISTS idx_inv_name_trgm ON shop_inventory USING gin (medicine_name gin_trgm_ops);`);
        await pool.query(`CREATE INDEX IF NOT EXISTS idx_sales_cust_name_trgm ON sales_invoices USING gin (customer_name gin_trgm_ops);`);
        await pool.query(`CREATE INDEX IF NOT EXISTS idx_sales_cust_mobile_trgm ON sales_invoices USING gin (customer_mobile gin_trgm_ops);`);

        console.log("✅ Database Verified, Indexes & Schema Ready!");
    } catch (err) {
        console.error("⚠️ DB Auto-Fix Error:", err.message);
    }
};
initializeDB();

// JWT Auth Middleware
const authenticateToken = (req, res, next) => {
    const authHeader = req.headers['authorization'];
    const token = authHeader && authHeader.split(' ')[1];
    if (!token) return res.status(401).json({ error: 'Access denied. Token missing.' });

    jwt.verify(token, JWT_SECRET, (err, decoded) => {
        if (err) return res.status(403).json({ error: 'Invalid or expired token.' });
        req.user = decoded; // { owner_id }
        next();
    });
};

app.get('/', (req, res) => {
    res.send('Medical Shop API v2 (Scalable & Secure) is running...');
});

// ================= AUTH ROUTES =================

app.post('/api/register', async (req, res) => {
    const { owner_name, mobile, password, shop_name } = req.body;
    if (!owner_name || !mobile || !password || !shop_name) {
        return res.status(400).json({ error: 'All fields are required.' });
    }
    try {
        const salt = await bcrypt.genSalt(10);
        const password_hash = await bcrypt.hash(password, salt);
        const newOwner = await pool.query(
            'INSERT INTO shop_owners (owner_name, mobile, password_hash, shop_name) VALUES ($1, $2, $3, $4) RETURNING owner_id, owner_name, shop_name',
            [owner_name.trim(), mobile.trim(), password_hash, shop_name.trim()]
        );
        const owner = newOwner.rows[0];
        const token = jwt.sign({ owner_id: owner.owner_id }, JWT_SECRET, { expiresIn: '30d' });
        res.json({ success: true, message: 'Account Created Successfully!', token, data: owner });
    } catch (err) {
        console.error('Register Error:', err.message);
        res.status(500).json({ error: 'Registration Failed. Mobile number may already exist.' });
    }
});

app.post('/api/login', async (req, res) => {
    const { mobile, password } = req.body;
    try {
        const user = await pool.query('SELECT * FROM shop_owners WHERE mobile = $1', [mobile]);
        if (user.rows.length === 0) return res.status(401).json({ error: 'User not found!' });

        const validPassword = await bcrypt.compare(password, user.rows[0].password_hash);
        if (!validPassword) return res.status(401).json({ error: 'Incorrect Password!' });

        const owner_id = user.rows[0].owner_id;
        const token = jwt.sign({ owner_id }, JWT_SECRET, { expiresIn: '30d' });

        res.json({
            success: true,
            message: 'Login Successful!',
            owner_id,
            token,
            shop_name: user.rows[0].shop_name
        });
    } catch (err) {
        console.error('Login Error:', err.message);
        res.status(500).json({ error: 'Login Failed' });
    }
});

// ================= DASHBOARD & INVENTORY =================

app.get('/api/dashboard-stats/:owner_id', authenticateToken, async (req, res) => {
    const owner_id = req.user.owner_id;
    try {
        const [invStats, salesStats, ownerQuery] = await Promise.all([
            pool.query(
                `SELECT
                    COUNT(*) FILTER (WHERE quantity > 0) AS total_medicines,
                    COUNT(*) FILTER (WHERE quantity > 0 AND quantity < 10) AS low_stock,
                    COUNT(*) FILTER (WHERE quantity > 0 AND expiry_date_dt > CURRENT_DATE AND expiry_date_dt <= CURRENT_DATE + INTERVAL '90 days') AS near_expiry
                 FROM shop_inventory WHERE owner_id = $1`,
                [owner_id]
            ),
            pool.query(
                `SELECT COALESCE(SUM(total_amount), 0) AS today_sales, COUNT(*) AS today_bills
                 FROM sales_invoices WHERE owner_id = $1 AND sale_date >= CURRENT_DATE`,
                [owner_id]
            ),
            pool.query('SELECT shop_name FROM shop_owners WHERE owner_id = $1', [owner_id])
        ]);

        res.json({
            success: true,
            data: {
                total_medicines: parseInt(invStats.rows[0].total_medicines),
                low_stock: parseInt(invStats.rows[0].low_stock),
                near_expiry: parseInt(invStats.rows[0].near_expiry),
                today_sales: parseFloat(salesStats.rows[0].today_sales),
                today_bills: parseInt(salesStats.rows[0].today_bills),
                shop_name: ownerQuery.rows.length > 0 ? ownerQuery.rows[0].shop_name : 'Medical Store'
            }
        });
    } catch (err) {
        console.error('Dashboard Stats Error:', err.message);
        res.status(500).json({ error: 'Failed to fetch dashboard stats' });
    }
});

app.get('/api/inventory/:owner_id', authenticateToken, async (req, res) => {
    const owner_id = req.user.owner_id;
    const page = parseInt(req.query.page) || 1;
    const limit = Math.min(parseInt(req.query.limit) || 200, 500);
    const offset = (page - 1) * limit;
    const search = req.query.search ? `%${req.query.search.trim()}%` : null;

    try {
        let query = 'SELECT * FROM shop_inventory WHERE owner_id = $1 AND quantity > 0';
        const params = [owner_id];

        if (search) {
            query += ' AND (medicine_name ILIKE $2 OR barcode = $3)';
            params.push(search, req.query.search.trim());
        }

        query += ` ORDER BY medicine_name ASC LIMIT $${params.length + 1} OFFSET $${params.length + 2}`;
        params.push(limit, offset);

        const inventory = await pool.query(query, params);
        res.json({ success: true, page, limit, data: inventory.rows });
    } catch (err) {
        console.error('Inventory Fetch Error:', err.message);
        res.status(500).json({ error: 'Failed to fetch inventory' });
    }
});

app.post('/api/add-medicine', authenticateToken, async (req, res) => {
    const owner_id = req.user.owner_id;
    const { inventory_id, medicine_name, batch_no, quantity, mrp, expiry_date, barcode, tablets_per_strip } = req.body;

    try {
        const cleanName = medicine_name ? medicine_name.trim() : '';
        const finalTps = parseInt(tablets_per_strip) > 0 ? parseInt(tablets_per_strip) : 1;
        const finalMrp = parseFloat(mrp) || 0;
        const finalBatch = batch_no ? batch_no.trim() : '';
        const finalExpiry = expiry_date ? expiry_date.trim() : '';
        const expiryDateDt = parseExpiryToDate(finalExpiry);

        let targetId = inventory_id;

        if (!targetId && cleanName) {
            const findMed = await pool.query(
                `SELECT inventory_id FROM shop_inventory
                 WHERE owner_id = $1
                   AND LOWER(TRIM(medicine_name)) = LOWER(TRIM($2))
                   AND COALESCE(batch_no, '') = $3
                   AND mrp = $4
                   AND COALESCE(expiry_date, '') = $5
                 LIMIT 1`,
                [owner_id, cleanName, finalBatch, finalMrp, finalExpiry]
            );
            if (findMed.rows.length > 0) targetId = findMed.rows[0].inventory_id;
        }

        if (targetId) {
            const updatedMedicine = await pool.query(
                `UPDATE shop_inventory
                 SET quantity = quantity + $1,
                     tablets_per_strip = $2,
                     expiry_date_dt = COALESCE($3, expiry_date_dt)
                 WHERE inventory_id = $4 AND owner_id = $5 RETURNING *`,
                [parseFloat(quantity) || 0, finalTps, expiryDateDt, targetId, owner_id]
            );
            res.json({ success: true, message: 'Stock & Pack Size Updated! 🔄', data: updatedMedicine.rows[0] });
        } else {
            const newMedicine = await pool.query(
                `INSERT INTO shop_inventory (owner_id, medicine_name, batch_no, quantity, mrp, expiry_date, expiry_date_dt, barcode, tablets_per_strip)
                 VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9) RETURNING *`,
                [owner_id, cleanName, finalBatch, parseFloat(quantity) || 0, finalMrp, finalExpiry, expiryDateDt, barcode || null, finalTps]
            );
            res.json({ success: true, message: 'New Medicine Batch Added! ✅', data: newMedicine.rows[0] });
        }
    } catch (err) {
        console.error('❌ Add Medicine Server Error:', err.message);
        res.status(500).json({ error: 'Failed to process medicine.' });
    }
});

app.delete('/api/delete-medicine/:inventory_id', authenticateToken, async (req, res) => {
    const owner_id = req.user.owner_id;
    const { inventory_id } = req.params;
    try {
        await pool.query('DELETE FROM shop_inventory WHERE inventory_id = $1 AND owner_id = $2', [inventory_id, owner_id]);
        res.json({ success: true, message: 'Medicine deleted successfully from inventory!' });
    } catch (err) {
        console.error('Delete Error:', err.message);
        res.status(500).json({ error: 'Failed to delete medicine' });
    }
});

app.put('/api/inventory/quick-edit/:id', authenticateToken, async (req, res) => {
    const owner_id = req.user.owner_id;
    const { id } = req.params;
    const { tablets_per_strip } = req.body;
    try {
        await pool.query(
            'UPDATE shop_inventory SET tablets_per_strip = $1 WHERE inventory_id = $2 AND owner_id = $3',
            [parseInt(tablets_per_strip) || 1, id, owner_id]
        );
        res.json({ success: true, message: 'Pack size updated successfully!' });
    } catch (err) {
        console.error('Quick Edit Error:', err.message);
        res.status(500).json({ error: 'Failed to update pack size' });
    }
});

app.get('/api/near-expiry/:owner_id', authenticateToken, async (req, res) => {
    const owner_id = req.user.owner_id;
    try {
        const result = await pool.query(
            `SELECT * FROM shop_inventory
             WHERE owner_id = $1 AND quantity > 0
               AND expiry_date_dt > CURRENT_DATE
               AND expiry_date_dt <= CURRENT_DATE + INTERVAL '90 days'
             ORDER BY expiry_date_dt ASC`,
            [owner_id]
        );
        res.json({ success: true, data: result.rows });
    } catch (err) {
        console.error(err.message);
        res.status(500).json({ error: 'Failed to fetch near expiry medicines' });
    }
});

app.get('/api/expired-medicines/:owner_id', authenticateToken, async (req, res) => {
    const owner_id = req.user.owner_id;
    try {
        const result = await pool.query(
            `SELECT * FROM shop_inventory
             WHERE owner_id = $1 AND quantity > 0
               AND expiry_date_dt <= CURRENT_DATE
             ORDER BY expiry_date_dt ASC`,
            [owner_id]
        );
        res.json({ success: true, data: result.rows });
    } catch (err) {
        console.error(err.message);
        res.status(500).json({ error: 'Failed to fetch expired medicines' });
    }
});

app.get('/api/low-stock/:owner_id', authenticateToken, async (req, res) => {
    const owner_id = req.user.owner_id;
    try {
        const inventory = await pool.query(
            'SELECT * FROM shop_inventory WHERE owner_id = $1 AND quantity > 0 AND quantity < 10 ORDER BY quantity ASC',
            [owner_id]
        );
        res.json({ success: true, data: inventory.rows });
    } catch (err) {
        console.error('Low Stock Error:', err.message);
        res.status(500).json({ error: 'Failed to fetch low stock medicines' });
    }
});

// ================= BILLING & RETURNS =================

app.post('/api/new-sale', authenticateToken, async (req, res) => {
    const owner_id = req.user.owner_id;
    const { cart_items, total_amount, customer_mobile, customer_name } = req.body;
    const client = await pool.connect();

    try {
        await client.query('BEGIN');
        const invoiceNo = 'INV-' + Date.now();
        const finalName = (customer_name && customer_name.trim() !== '') ? customer_name.trim() : 'Walk-in Customer';

        const saleResult = await client.query(
            'INSERT INTO sales_invoices (invoice_no, owner_id, customer_name, customer_mobile, total_amount) VALUES ($1, $2, $3, $4, $5) RETURNING invoice_id',
            [invoiceNo, owner_id, finalName, customer_mobile || '', total_amount]
        );
        const invoiceId = saleResult.rows[0].invoice_id;

        for (let item of cart_items) {
            await client.query(
                'UPDATE shop_inventory SET quantity = GREATEST(quantity - $1, 0) WHERE inventory_id = $2 AND owner_id = $3',
                [item.sell_quantity, item.inventory_id, owner_id]
            );
            await client.query(
                'INSERT INTO sale_items (invoice_id, medicine_name, quantity, mrp) VALUES ($1, $2, $3, $4)',
                [invoiceId, item.medicine_name, item.sell_quantity, item.mrp]
            );
        }

        await client.query('COMMIT');
        res.json({ success: true, message: 'Bill Generated Successfully!', invoice_no: invoiceNo });
    } catch (err) {
        await client.query('ROLLBACK');
        console.error('Sale Error:', err.message);
        res.status(500).json({ error: 'Failed to process sale' });
    } finally {
        client.release();
    }
});

// N+1 Fixed: Single Query
app.get('/api/todays-bills/:owner_id', authenticateToken, async (req, res) => {
    const owner_id = req.user.owner_id;
    try {
        const result = await pool.query(
            `SELECT si.invoice_id, si.invoice_no, si.customer_name, si.customer_mobile, si.total_amount, si.sale_date,
                    COALESCE(
                        json_agg(
                            json_build_object('medicine_name', item.medicine_name, 'quantity', item.quantity)
                        ) FILTER (WHERE item.item_id IS NOT NULL), '[]'
                    ) AS items
             FROM sales_invoices si
             LEFT JOIN sale_items item ON si.invoice_id = item.invoice_id
             WHERE si.owner_id = $1 AND si.sale_date >= CURRENT_DATE
             GROUP BY si.invoice_id
             ORDER BY si.sale_date DESC`,
            [owner_id]
        );
        res.json({ success: true, data: result.rows });
    } catch (err) {
        console.error('Todays Bills Error:', err.message);
        res.status(500).json({ error: 'Failed to fetch todays bills' });
    }
});

// N+1 Fixed: Single Query
app.get('/api/recent-bills/:owner_id', authenticateToken, async (req, res) => {
    const owner_id = req.user.owner_id;
    try {
        const result = await pool.query(
            `SELECT si.invoice_id, si.invoice_no, si.customer_name, si.customer_mobile, si.total_amount, si.sale_date,
                    COALESCE(
                        json_agg(
                            json_build_object(
                                'item_id', item.item_id,
                                'medicine_name', item.medicine_name,
                                'quantity', item.quantity,
                                'mrp', item.mrp,
                                'tps', COALESCE((SELECT tablets_per_strip FROM shop_inventory WHERE medicine_name = item.medicine_name AND owner_id = $1 LIMIT 1), 1)
                            )
                        ) FILTER (WHERE item.item_id IS NOT NULL), '[]'
                    ) AS items
             FROM sales_invoices si
             LEFT JOIN sale_items item ON si.invoice_id = item.invoice_id
             WHERE si.owner_id = $1 AND si.sale_date >= CURRENT_DATE - INTERVAL '15 days'
             GROUP BY si.invoice_id
             ORDER BY si.sale_date DESC
             LIMIT 100`,
            [owner_id]
        );
        res.json({ success: true, data: result.rows });
    } catch (err) {
        console.error('Recent Bills Error:', err.message);
        res.status(500).json({ error: 'Failed to fetch recent bills' });
    }
});

app.get('/api/search-bills/:owner_id', authenticateToken, async (req, res) => {
    const owner_id = req.user.owner_id;
    const { query } = req.query;
    try {
        const searchTerm = `%${(query || '').trim()}%`;
        const searchResult = await pool.query(
            `SELECT si.invoice_id, si.invoice_no, si.customer_name, si.customer_mobile, si.total_amount, si.sale_date,
                    COALESCE(
                        json_agg(
                            json_build_object(
                                'item_id', item.item_id,
                                'medicine_name', item.medicine_name,
                                'quantity', item.quantity,
                                'mrp', item.mrp
                            )
                        ) FILTER (WHERE item.item_id IS NOT NULL), '[]'
                    ) AS items
             FROM sales_invoices si
             LEFT JOIN sale_items item ON si.invoice_id = item.invoice_id
             WHERE si.owner_id = $1
               AND (si.customer_mobile ILIKE $2 OR si.customer_name ILIKE $2)
             GROUP BY si.invoice_id
             ORDER BY si.sale_date DESC
             LIMIT 20`,
            [owner_id, searchTerm]
        );
        res.json({ success: true, data: searchResult.rows });
    } catch (err) {
        console.error('❌ Search Bill Error:', err.message);
        res.status(500).json({ error: 'Failed to search bills.' });
    }
});

app.post('/api/return-medicine', authenticateToken, async (req, res) => {
    const owner_id = req.user.owner_id;
    const { invoice_id, item_id, medicine_name, return_quantity, mrp, refund_amount } = req.body;
    const client = await pool.connect();

    try {
        await client.query('BEGIN');

        const itemUpdate = await client.query(
            `UPDATE sale_items SET quantity = quantity - $1 WHERE item_id = $2 RETURNING quantity`,
            [return_quantity, item_id]
        );

        if (itemUpdate.rows.length > 0 && itemUpdate.rows[0].quantity <= 0) {
            await client.query(`DELETE FROM sale_items WHERE item_id = $1`, [item_id]);
        }

        const finalRefund = refund_amount ? parseFloat(refund_amount) : (return_quantity * mrp);

        await client.query(
            `UPDATE sales_invoices SET total_amount = GREATEST(total_amount - $1, 0) WHERE invoice_id = $2 AND owner_id = $3`,
            [finalRefund, invoice_id, owner_id]
        );

        const invUpdate = await client.query(
            `UPDATE shop_inventory SET quantity = quantity + $1
             WHERE owner_id = $2 AND medicine_name = $3 AND mrp = $4 RETURNING *`,
            [return_quantity, owner_id, medicine_name, mrp]
        );

        if (invUpdate.rows.length === 0) {
            await client.query(
                `INSERT INTO shop_inventory (owner_id, medicine_name, quantity, mrp, batch_no, expiry_date)
                 VALUES ($1, $2, $3, $4, 'RETURNED', '12/2099')`,
                [owner_id, medicine_name, return_quantity, mrp]
            );
        }

        await client.query('COMMIT');
        res.json({
            success: true,
            message: `Returned ${return_quantity} ${medicine_name} successfully! Refund: ₹${finalRefund.toFixed(2)}`
        });
    } catch (err) {
        await client.query('ROLLBACK');
        console.error('Return Medicine Error:', err.message);
        res.status(500).json({ error: 'Failed to process return' });
    } finally {
        client.release();
    }
});

// ================= REPORTS & PROFILE =================

app.get('/api/accounts-report/:owner_id', authenticateToken, async (req, res) => {
    const owner_id = req.user.owner_id;
    try {
        const result = await pool.query(
            `SELECT
                COALESCE(SUM(total_amount) FILTER (WHERE sale_date >= CURRENT_DATE), 0) AS today,
                COALESCE(SUM(total_amount) FILTER (WHERE sale_date >= date_trunc('week', CURRENT_DATE)), 0) AS weekly,
                COALESCE(SUM(total_amount) FILTER (WHERE sale_date >= date_trunc('month', CURRENT_DATE)), 0) AS monthly,
                COALESCE(SUM(total_amount) FILTER (WHERE sale_date >= date_trunc('year', CURRENT_DATE)), 0) AS yearly,
                COALESCE(SUM(total_amount), 0) AS lifetime
             FROM sales_invoices WHERE owner_id = $1`,
            [owner_id]
        );
        const row = result.rows[0];
        res.json({
            success: true,
            data: {
                today: parseFloat(row.today),
                weekly: parseFloat(row.weekly),
                monthly: parseFloat(row.monthly),
                yearly: parseFloat(row.yearly),
                lifetime: parseFloat(row.lifetime)
            }
        });
    } catch (err) {
        console.error('Accounts Report Error:', err.message);
        res.status(500).json({ error: 'Failed to fetch accounts report' });
    }
});

app.get('/api/detailed-report/:owner_id/:type', authenticateToken, async (req, res) => {
    const owner_id = req.user.owner_id;
    const { type } = req.params;
    try {
        let query = '';
        if (type === 'month') {
            query = `SELECT to_char(sale_date, 'DD-Mon-YYYY') as label, SUM(total_amount) as total
                     FROM sales_invoices
                     WHERE owner_id = $1 AND date_trunc('month', sale_date) = date_trunc('month', CURRENT_DATE)
                     GROUP BY label, DATE(sale_date) ORDER BY DATE(sale_date) DESC`;
        } else if (type === 'year') {
            query = `SELECT to_char(sale_date, 'FMMonth') as label, SUM(total_amount) as total, EXTRACT(month FROM sale_date) as m_num
                     FROM sales_invoices
                     WHERE owner_id = $1 AND date_trunc('year', sale_date) = date_trunc('year', CURRENT_DATE)
                     GROUP BY label, m_num ORDER BY m_num DESC`;
        } else if (type === 'lifetime') {
            query = `SELECT EXTRACT(year FROM sale_date)::text as label, SUM(total_amount) as total
                     FROM sales_invoices WHERE owner_id = $1
                     GROUP BY label ORDER BY label DESC LIMIT 10`;
        } else {
            return res.status(400).json({ error: 'Invalid type' });
        }

        const result = await pool.query(query, [owner_id]);
        res.json({ success: true, data: result.rows });
    } catch (err) {
        console.error('Detailed Report Error:', err.message);
        res.status(500).json({ error: 'Failed to fetch detailed report' });
    }
});

app.get('/api/owner-profile/:owner_id', authenticateToken, async (req, res) => {
    const owner_id = req.user.owner_id;
    try {
        const owner = await pool.query(
            'SELECT owner_name, mobile, shop_name FROM shop_owners WHERE owner_id = $1',
            [owner_id]
        );
        if (owner.rows.length === 0) return res.status(404).json({ error: 'Owner not found' });
        res.json({ success: true, data: owner.rows[0] });
    } catch (err) {
        console.error(err.message);
        res.status(500).json({ error: 'Failed to fetch profile' });
    }
});

app.put('/api/update-profile/:owner_id', authenticateToken, async (req, res) => {
    const owner_id = req.user.owner_id;
    const { owner_name, mobile, shop_name } = req.body;
    try {
        const updatedOwner = await pool.query(
            'UPDATE shop_owners SET owner_name = $1, mobile = $2, shop_name = $3 WHERE owner_id = $4 RETURNING owner_name, mobile, shop_name',
            [owner_name, mobile, shop_name, owner_id]
        );
        if (updatedOwner.rows.length === 0) return res.status(404).json({ error: 'Owner not found' });
        res.json({ success: true, message: 'Profile updated successfully!', data: updatedOwner.rows[0] });
    } catch (err) {
        console.error('Update Profile Error:', err.message);
        res.status(500).json({ error: 'Failed to update profile. Mobile number might already exist.' });
    }
});

const PORT = process.env.PORT || 5000;
app.listen(PORT, () => {
    console.log(`Server is running on port ${PORT}`);
});
