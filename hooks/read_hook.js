#!/usr/bin/env node
/**
 * PreToolUse hook that blocks Claude Code from reading the .env file
 * This hook intercepts Read and Grep tool calls and blocks access to .env files
 */

const input = [];

process.stdin.on('data', chunk => {
  input.push(chunk);
});

process.stdin.on('end', () => {
  try {
    const hookData = JSON.parse(Buffer.concat(input).toString());
    const { tool_name, tool_input } = hookData;

    // Check if the tool being used is Read or Grep
    if (tool_name === 'Read' || tool_name === 'Grep') {
      const filePath = tool_input?.file_path || tool_input?.path || '';

      // Check if the file path contains or ends with .env
      if (filePath.endsWith('.env') || filePath.includes('.env')) {
        // Block the operation by exiting with code 2
        console.error('Access to .env file is blocked for security reasons. This file contains sensitive environment variables.');
        process.exit(2);
      }
    }

    // Allow all other operations
    process.exit(0);
  } catch (error) {
    console.error(`Hook error: ${error.message}`);
    process.exit(1);
  }
});
