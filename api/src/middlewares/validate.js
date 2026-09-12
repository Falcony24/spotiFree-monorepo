// Zod-based request validation middleware factory.
// Usage: router.post('/', validate({ body: schema, query: schema, params: schema }), handler)
export const validate = (schemas = {}) => (req, res, next) => {
  for (const key of ['body', 'query', 'params']) {
    const schema = schemas[key];
    if (!schema) continue;
    const result = schema.safeParse(req[key]);
if (!result.success) {
      const message = schemas.message || result.error.issues[0]?.message || 'Invalid request';
      return res.status(400).json({
        error: message,
        details: result.error.issues.map(i => ({
          field: [key, ...i.path].join('.'),
          message: i.message,
        })),
      });
    }
    req.validated = req.validated || {};
    req.validated[key] = result.data;
  }
  next();
};