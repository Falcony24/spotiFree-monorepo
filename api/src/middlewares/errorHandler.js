const errorHandler = (err, req, res, _next) => {
  if (err.type === 'entity.too.large') {
    return res.status(413).json({ error: 'Request body too large' });
  }

  console.error(err.stack);
  return res.status(500).json({ error: 'Internal server error' });
};

export default errorHandler;